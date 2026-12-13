import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import {
  CreateRecordRequest,
  Record,
  UpdateRecordRequest,
} from '@/@types/records'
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
    onSuccess,
    onError: (err) => {
      if (!(err instanceof BindError)) return
      queryClient.invalidateQueries({ queryKey: ['records'] })
      onBindError()
    },
  })
}

export const useUpdateRecord = (onSuccess: (d: Record) => void) => {
  const { requireScope } = useScope()

  return useMutation({
    mutationFn: async (request: UpdateRecordRequest) => {
      const s = requireScope()
      const wire = await vaultApi.updateRecord({
        id: request.id,
        ...(await sealRecord(s, request.id, request)),
      })
      return openRecord(s, wire)
    },
    onSuccess,
  })
}

export const useDeleteRecord = (onSuccess: () => void) =>
  useMutation({ mutationFn: vaultApi.deleteRecord, onSuccess })
