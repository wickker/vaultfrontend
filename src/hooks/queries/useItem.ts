import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import { CreateItemRequest, Item, UpdateItemRequest } from '@/@types/items'
import useAxiosConfig from '@/hooks/useAxiosConfig'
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

const useItem = () => {
  const { initConfig } = useAxiosConfig()
  const { scope, requireScope } = useScope()
  const queryClient = useQueryClient()

  const useGetItemsQuery = () =>
    useQuery({
      queryKey: QUERY_KEYS.GET_ITEMS,
      queryFn: async () => {
        const rows = await vaultApi.getItems(
          initConfig({ order_by: GetItemsOrderBy.NAME_ASC })
        )()
        const s = requireScope()
        return Promise.all(rows.map((r) => openItem(s, r)))
      },
      enabled: !!scope,
      retry: false,
    })

  const useCreateItemMutation = (
    onSuccess: () => void,
    onBindError: () => void
  ) =>
    useMutation({
      mutationFn: async (request: CreateItemRequest) => {
        const s = requireScope()
        const bound = await createThenBind(
          async () =>
            vaultApi.createItem(initConfig())({
              name: await sealField(
                s,
                'items',
                'pending',
                'name',
                request.name
              ),
              category_id: request.category_id,
              enc_version: CLIENT_ENC_VERSION,
            }),
          async (id) =>
            vaultApi.updateItem(initConfig())({
              id,
              name: await sealField(s, 'items', id, 'name', request.name),
              category_id: request.category_id,
              enc_version: CLIENT_ENC_VERSION,
            })
        )
        return openItem(s, bound)
      },
      onSuccess,
      onError: (err) => {
        if (!(err instanceof BindError)) return
        queryClient.invalidateQueries({ queryKey: QUERY_KEYS.GET_ITEMS })
        onBindError()
      },
    })

  const useUpdateItemMutation = (onSuccess: (d: Item) => void) =>
    useMutation({
      mutationFn: async (request: UpdateItemRequest) => {
        const s = requireScope()
        const wire = await vaultApi.updateItem(initConfig())({
          id: request.id,
          name: await sealField(s, 'items', request.id, 'name', request.name),
          category_id: request.category_id,
          enc_version: CLIENT_ENC_VERSION,
        })
        return openItem(s, wire)
      },
      onSuccess,
    })

  const useDeleteItemMutation = (onSuccess: () => void) =>
    useMutation({
      mutationFn: vaultApi.deleteItem(initConfig()),
      onSuccess,
    })

  return {
    useCreateItemMutation,
    useDeleteItemMutation,
    useGetItemsQuery,
    useUpdateItemMutation,
  }
}

export default useItem
