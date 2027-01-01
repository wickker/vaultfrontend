import {
  useIsMutating,
  useMutation,
  useQuery,
  useQueryClient,
} from '@tanstack/react-query'
import { GetRecordsByItemResponse } from '@/@types/records'
import useEncryptionScope from '@/hooks/useEncryptionScope'
import vaultApi from '@/services'
import { MUTATION_KEYS, QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  BindError,
  createThenBind,
  openRecordType,
  sealRecordType,
  sortRecords,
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
          rows.map(async (r) => ({
            ...(await openRecordType(requiredEncryptionScope, r)),
            recordCount: r.record_count,
          }))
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
    mutationKey: MUTATION_KEYS.CREATE_RECORD_TYPE,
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
        (types) =>
          types && sortRecordTypes([...types, { ...type, recordCount: 0 }])
      )
    },
    onError: (err) => {
      if (!(err instanceof BindError)) return
      void queryClient.invalidateQueries({ queryKey })
    },
  })
}

export const useIsCreatingRecordType = () =>
  useIsMutating({ mutationKey: MUTATION_KEYS.CREATE_RECORD_TYPE }) > 0

export const useUpdateRecordType = () => {
  const { requireEncryptionScope } = useEncryptionScope()
  const queryClient = useQueryClient()
  const queryKey = QUERY_KEYS.GET_RECORD_TYPES

  return useMutation({
    // One at a time, so a slow rename can't land after a later one.
    scope: { id: 'update-record-type' },
    mutationFn: async (request: {
      id: number
      name: string
      isHidden: boolean
    }) => {
      const encryptionScope = requireEncryptionScope()
      const wire = await vaultApi.updateRecordType({
        id: request.id,
        ...(await sealRecordType(encryptionScope, request.id, request)),
      })
      return openRecordType(encryptionScope, wire)
    },
    onSuccess: async (type) => {
      // An answer asked for before the change would put the old name back, and
      // show a value you just hid.
      await Promise.all([
        queryClient.cancelQueries({ queryKey }),
        queryClient.cancelQueries({ queryKey: ['records'] }),
      ])
      queryClient.setQueryData(
        queryKey,
        (types) =>
          types &&
          sortRecordTypes(
            types.map((t) =>
              t.id === type.id ? { ...type, recordCount: t.recordCount } : t
            )
          )
      )
      // Records show the change at once, and Hide value takes hold even if the
      // reload below is slow.
      queryClient.setQueriesData<GetRecordsByItemResponse>(
        { queryKey: ['records'] },
        (data) =>
          data && {
            ...data,
            records: sortRecords(
              data.records.map((r) =>
                r.type?.kind === 'custom' && r.type.id === type.id
                  ? { ...r, type }
                  : r
              )
            ),
          }
      )
      void queryClient.invalidateQueries({ queryKey })
      void queryClient.invalidateQueries({ queryKey: ['records'] })
    },
  })
}

export const useDeleteRecordType = () => {
  const queryClient = useQueryClient()
  const queryKey = QUERY_KEYS.GET_RECORD_TYPES

  return useMutation({
    mutationFn: vaultApi.deleteRecordType,
    onSuccess: async (_res, id) => {
      await queryClient.cancelQueries({ queryKey })
      queryClient.setQueryData(
        queryKey,
        (types) => types && types.filter((t) => t.id !== id)
      )
      void queryClient.invalidateQueries({ queryKey })
      void queryClient.invalidateQueries({ queryKey: ['records'] })
    },
  })
}
