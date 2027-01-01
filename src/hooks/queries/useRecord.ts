import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import { CreateRecordRequest, UpdateRecordRequest } from '@/@types/records'
import useEncryptionScope from '@/hooks/useEncryptionScope'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  BindError,
  createThenBind,
  openRecord,
  openRecordsByItem,
  EncryptionScope,
  sealField,
  sortRecords,
} from '@/utils/functions/rows'

const sealRecord = async (
  encryptionScope: EncryptionScope,
  id: number | 'pending',
  request: { name: string; value: string }
) => {
  const [name, value] = await Promise.all([
    sealField(encryptionScope, 'records', id, 'name', request.name),
    sealField(encryptionScope, 'records', id, 'value', request.value),
  ])
  return { name, value, enc_version: CLIENT_ENC_VERSION }
}

export const useRecordsByItemQuery = (itemId: number) => {
  const { encryptionScope, requireEncryptionScope } = useEncryptionScope()

  return useQuery({
    queryKey: QUERY_KEYS.GET_RECORDS(itemId),
    queryFn: async () => {
      const wire = await vaultApi.getRecordsByItem(itemId)
      return openRecordsByItem(requireEncryptionScope(), wire)
    },
    enabled: !!itemId && !!encryptionScope,
    retry: false,
  })
}

export const useCreateRecord = (
  onSuccess: () => void,
  onBindError: () => void
) => {
  const { requireEncryptionScope } = useEncryptionScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: CreateRecordRequest) => {
      const encryptionScope = requireEncryptionScope()
      const bound = await createThenBind(
        async () =>
          vaultApi.createRecord({
            ...(await sealRecord(encryptionScope, 'pending', request)),
            item_id: request.item_id,
          }),
        async (id) =>
          vaultApi.updateRecord({
            id,
            ...(await sealRecord(encryptionScope, id, request)),
          })
      )
      return openRecord(encryptionScope, bound)
    },
    onSuccess: (_record, request) => {
      void queryClient.invalidateQueries({
        queryKey: QUERY_KEYS.GET_RECORDS(request.item_id),
      })
      onSuccess()
    },
    onError: (err) => {
      if (!(err instanceof BindError)) return
      void queryClient.invalidateQueries({ queryKey: ['records'] })
      onBindError()
    },
  })
}

export const useUpdateRecord = (itemId: number, onSuccess: () => void) => {
  const { requireEncryptionScope } = useEncryptionScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: UpdateRecordRequest) => {
      const encryptionScope = requireEncryptionScope()
      const wire = await vaultApi.updateRecord({
        id: request.id,
        ...(await sealRecord(encryptionScope, request.id, request)),
      })
      return openRecord(encryptionScope, wire)
    },
    onSuccess: (record) => {
      queryClient.setQueryData(
        QUERY_KEYS.GET_RECORDS(itemId),
        (data) =>
          data && {
            ...data,
            records: sortRecords(
              data.records.map((r) => (r.id === record.id ? record : r))
            ),
          }
      )
      onSuccess()
    },
  })
}

export const useDeleteRecord = (itemId: number, onSuccess: () => void) => {
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: vaultApi.deleteRecord,
    onSuccess: (_res, id) => {
      queryClient.setQueryData(
        QUERY_KEYS.GET_RECORDS(itemId),
        (data) =>
          data && { ...data, records: data.records.filter((r) => r.id !== id) }
      )
      onSuccess()
    },
  })
}
