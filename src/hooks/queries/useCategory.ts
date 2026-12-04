import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  Category,
  CreateCategoryRequest,
  UpdateCategoryRequest,
} from '@/@types/categories'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import useAxiosConfig from '@/hooks/useAxiosConfig'
import useScope from '@/hooks/useScope'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  BindError,
  createThenBind,
  openCategory,
  sealField,
} from '@/utils/functions/rows'

const useCategory = () => {
  const { initConfig } = useAxiosConfig()
  const { scope, requireScope } = useScope()
  const queryClient = useQueryClient()

  const useGetCategoriesQuery = () =>
    useQuery({
      queryKey: QUERY_KEYS.GET_CATEGORIES,
      queryFn: async () => {
        const rows = await vaultApi.getCategories(initConfig())()
        return Promise.all(rows.map((r) => openCategory(requireScope(), r)))
      },
      enabled: !!scope,
      retry: false,
    })

  const useCreateCategoryMutation = (
    onSuccess: () => void,
    onBindError: () => void
  ) =>
    useMutation({
      mutationFn: async (request: CreateCategoryRequest) => {
        const s = requireScope()
        const bound = await createThenBind(
          async () =>
            vaultApi.createCategory(initConfig())({
              name: await sealField(
                s,
                'categories',
                'pending',
                'name',
                request.name
              ),
              color: request.color,
              enc_version: CLIENT_ENC_VERSION,
            }),
          async (id) =>
            vaultApi.updateCategory(initConfig())({
              id,
              name: await sealField(s, 'categories', id, 'name', request.name),
              color: request.color,
              enc_version: CLIENT_ENC_VERSION,
            })
        )
        return openCategory(s, bound)
      },
      onSuccess,
      onError: (err) => {
        if (!(err instanceof BindError)) return
        queryClient.invalidateQueries({ queryKey: QUERY_KEYS.GET_CATEGORIES })
        onBindError()
      },
    })

  const useUpdateCategoryMutation = (onSuccess: (d: Category) => void) =>
    useMutation({
      mutationFn: async (request: UpdateCategoryRequest) => {
        const s = requireScope()
        const wire = await vaultApi.updateCategory(initConfig())({
          id: request.id,
          name: await sealField(
            s,
            'categories',
            request.id,
            'name',
            request.name
          ),
          color: request.color,
          enc_version: CLIENT_ENC_VERSION,
        })
        return openCategory(s, wire)
      },
      onSuccess,
    })

  const useDeleteCategoryMutation = (onSuccess: () => void) =>
    useMutation({
      mutationFn: vaultApi.deleteCategory(initConfig()),
      onSuccess,
    })

  return {
    useCreateCategoryMutation,
    useDeleteCategoryMutation,
    useGetCategoriesQuery,
    useUpdateCategoryMutation,
  }
}

export default useCategory
