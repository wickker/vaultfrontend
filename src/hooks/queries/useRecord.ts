import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import { CreateRecordRequest, UpdateRecordRequest } from '@/@types/records'
import useScope from '@/hooks/useScope'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  BindError,
  createThenBind,
  openRecord,
  openRecordsByItem,
  Scope,
  sealField,
  sortRecords,
} from '@/utils/functions/rows'

const sealRecord = async (
  s: Scope,
  id: number | 'pending',
  request: { name: string; value: string }
) => {
  const [name, value] = await Promise.all([
    sealField(s, 'records', id, 'name', request.name),
    sealField(s, 'records', id, 'value', request.value),
  ])
  return { name, value, enc_version: CLIENT_ENC_VERSION }
}

export const useRecordsByItemQuery = (itemId: number) => {
  const { scope, requireScope } = useScope()

  return useQuery({
    queryKey: QUERY_KEYS.GET_RECORDS(itemId),
    queryFn: async () => {
      const wire = await vaultApi.getRecordsByItem(itemId)
      return openRecordsByItem(requireScope(), wire)
    },
    enabled: !!itemId && !!scope,
    retry: false,
  })
}

export const useCreateRecord = (
  onSuccess: () => void,
  onBindError: () => void
) => {
  const { requireScope } = useScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: CreateRecordRequest) => {
      const s = requireScope()
      const bound = await createThenBind(
        async () =>
          vaultApi.createRecord({
            ...(await sealRecord(s, 'pending', request)),
            item_id: request.item_id,
          }),
        async (id) =>
          vaultApi.updateRecord({
            id,
            ...(await sealRecord(s, id, request)),
          })
      )
      return openRecord(s, bound)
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
  const { requireScope } = useScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: UpdateRecordRequest) => {
      const s = requireScope()
      const wire = await vaultApi.updateRecord({
        id: request.id,
        ...(await sealRecord(s, request.id, request)),
      })
      return openRecord(s, wire)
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
