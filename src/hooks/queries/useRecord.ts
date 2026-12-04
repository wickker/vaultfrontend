import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import {
  CreateRecordRequest,
  Record,
  UpdateRecordRequest,
} from '@/@types/records'
import useAxiosConfig from '@/hooks/useAxiosConfig'
import useScope from '@/hooks/useScope'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  BindError,
  createThenBind,
  openRecord,
  openRecordsByItem,
  sealField,
} from '@/utils/functions/rows'

const useRecord = () => {
  const { initConfig } = useAxiosConfig()
  const { scope, requireScope } = useScope()
  const queryClient = useQueryClient()

  const useGetRecordsByItemQuery = (itemId: number) =>
    useQuery({
      queryKey: QUERY_KEYS.GET_RECORDS(itemId),
      queryFn: async () => {
        const wire = await vaultApi.getRecordsByItem(initConfig({ itemId }))()
        return openRecordsByItem(requireScope(), wire)
      },
      enabled: !!itemId && !!scope,
      retry: false,
    })

  const sealRecord = async (
    id: number | 'pending',
    request: { name: string; value: string }
  ) => {
    const s = requireScope()
    const [name, value] = await Promise.all([
      sealField(s, 'records', id, 'name', request.name),
      sealField(s, 'records', id, 'value', request.value),
    ])
    return { name, value, enc_version: CLIENT_ENC_VERSION }
  }

  const useCreateRecordMutation = (
    onSuccess: () => void,
    onBindError: () => void
  ) =>
    useMutation({
      mutationFn: async (request: CreateRecordRequest) => {
        const bound = await createThenBind(
          async () =>
            vaultApi.createRecord(initConfig())({
              ...(await sealRecord('pending', request)),
              item_id: request.item_id,
            }),
          async (id) =>
            vaultApi.updateRecord(initConfig())({
              id,
              ...(await sealRecord(id, request)),
            })
        )
        return openRecord(requireScope(), bound)
      },
      onSuccess,
      onError: (err) => {
        if (!(err instanceof BindError)) return
        queryClient.invalidateQueries({ queryKey: ['records'] })
        onBindError()
      },
    })

  const useUpdateRecordMutation = (onSuccess: (d: Record) => void) =>
    useMutation({
      mutationFn: async (request: UpdateRecordRequest) => {
        const wire = await vaultApi.updateRecord(initConfig())({
          id: request.id,
          ...(await sealRecord(request.id, request)),
        })
        return openRecord(requireScope(), wire)
      },
      onSuccess,
    })

  const useDeleteRecordMutation = (onSuccess: () => void) =>
    useMutation({
      mutationFn: vaultApi.deleteRecord(initConfig()),
      onSuccess,
    })

  return {
    useCreateRecordMutation,
    useDeleteRecordMutation,
    useGetRecordsByItemQuery,
    useUpdateRecordMutation,
  }
}

export default useRecord
