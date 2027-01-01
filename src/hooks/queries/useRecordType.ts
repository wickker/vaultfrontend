import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import useEncryptionScope from '@/hooks/useEncryptionScope'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  BindError,
  createThenBind,
  openRecordType,
  sealRecordType,
  sortRecordTypes,
} from '@/utils/functions/rows'

export const useRecordTypesQuery = () => {
  const { encryptionScope, requireEncryptionScope } = useEncryptionScope()

  return useQuery({
    queryKey: QUERY_KEYS.GET_RECORD_TYPES,
    queryFn: async () => {
      const rows = await vaultApi.getRecordTypes()
      const requiredEncryptionScope = requireEncryptionScope()
      return sortRecordTypes(
        await Promise.all(
          rows.map((r) => openRecordType(requiredEncryptionScope, r))
        )
      )
    },
    enabled: !!encryptionScope,
    retry: false,
    // The Type list shows its own message and Retry.
    meta: { silent: true },
  })
}

export const useCreateRecordType = () => {
  const { requireEncryptionScope } = useEncryptionScope()
  const queryClient = useQueryClient()
  const queryKey = QUERY_KEYS.GET_RECORD_TYPES

  return useMutation({
    mutationFn: async (request: { name: string; isHidden: boolean }) => {
      const encryptionScope = requireEncryptionScope()
      const bound = await createThenBind(
        async () =>
          vaultApi.createRecordType(
            await sealRecordType(encryptionScope, 'pending', request)
          ),
        async (id) =>
          vaultApi.updateRecordType({
            id,
            ...(await sealRecordType(encryptionScope, id, request)),
          })
      )
      return openRecordType(encryptionScope, bound)
    },
    onSuccess: async (type) => {
      // A list still loading was asked for before this type existed.
      await queryClient.cancelQueries({ queryKey })
      queryClient.setQueryData(
        queryKey,
        (types) => types && sortRecordTypes([...types, type])
      )
    },
    onError: (err) => {
      if (!(err instanceof BindError)) return
      void queryClient.invalidateQueries({ queryKey })
    },
  })
}
