import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import { CreateItemRequest, UpdateItemRequest } from '@/@types/items'
import useScope from '@/hooks/useScope'
import vaultApi from '@/services'
import { GetItemsOrderBy } from '@/utils/constants/enums'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  BindError,
  createThenBind,
  openItem,
  sealField,
} from '@/utils/functions/rows'

export const useItemsQuery = () => {
  const { scope, requireScope } = useScope()

  return useQuery({
    queryKey: QUERY_KEYS.GET_ITEMS,
    queryFn: async () => {
      const rows = await vaultApi.getItems(GetItemsOrderBy.NAME_ASC)
      const s = requireScope()
      return Promise.all(rows.map((r) => openItem(s, r)))
    },
    enabled: !!scope,
    retry: false,
  })
}

export const useCreateItem = (
  onSuccess: () => void,
  onBindError: () => void
) => {
  const { requireScope } = useScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: CreateItemRequest) => {
      const s = requireScope()
      const bound = await createThenBind(
        async () =>
          vaultApi.createItem({
            name: await sealField(s, 'items', 'pending', 'name', request.name),
            category_id: request.category_id,
            enc_version: CLIENT_ENC_VERSION,
          }),
        async (id) =>
          vaultApi.updateItem({
            id,
            name: await sealField(s, 'items', id, 'name', request.name),
            category_id: request.category_id,
            enc_version: CLIENT_ENC_VERSION,
          })
      )
      return openItem(s, bound)
    },
    onSuccess: () => {
      void queryClient.invalidateQueries({ queryKey: QUERY_KEYS.GET_ITEMS })
      onSuccess()
    },
    onError: (err) => {
      if (!(err instanceof BindError)) return
      void queryClient.invalidateQueries({ queryKey: QUERY_KEYS.GET_ITEMS })
      onBindError()
    },
  })
}

export const useUpdateItem = (onSuccess: () => void) => {
  const { requireScope } = useScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: UpdateItemRequest) => {
      const s = requireScope()
      const wire = await vaultApi.updateItem({
        id: request.id,
        name: await sealField(s, 'items', request.id, 'name', request.name),
        category_id: request.category_id,
        enc_version: CLIENT_ENC_VERSION,
      })
      return openItem(s, wire)
    },
    onSuccess: (item) => {
      queryClient.setQueryData(QUERY_KEYS.GET_ITEMS, (items) =>
        items?.map((i) => (i.id === item.id ? item : i))
      )
      onSuccess()
    },
  })
}

export const useDeleteItem = (onSuccess: () => void) => {
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: vaultApi.deleteItem,
    onSuccess: (_res, id) => {
      queryClient.setQueryData(QUERY_KEYS.GET_ITEMS, (items) =>
        items?.filter((i) => i.id !== id)
      )
      onSuccess()
    },
  })
}
