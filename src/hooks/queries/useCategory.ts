import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  CreateCategoryRequest,
  UpdateCategoryRequest,
} from '@/@types/categories'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import useScope from '@/hooks/useScope'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import {
  DEFAULT_CATEGORY,
  ensureDefaultCategory,
} from '@/utils/functions/defaultCategory'
import {
  BindError,
  createThenBind,
  openCategory,
  Scope,
  sealField,
} from '@/utils/functions/rows'

const createCategory = async (s: Scope, request: CreateCategoryRequest) => {
  const bound = await createThenBind(
    async () =>
      vaultApi.createCategory({
        name: await sealField(s, 'categories', 'pending', 'name', request.name),
        color: request.color,
        enc_version: CLIENT_ENC_VERSION,
      }),
    async (id) =>
      vaultApi.updateCategory({
        id,
        name: await sealField(s, 'categories', id, 'name', request.name),
        color: request.color,
        enc_version: CLIENT_ENC_VERSION,
      })
  )
  return openCategory(s, bound)
}

const useInvalidateCategories = () => {
  const queryClient = useQueryClient()
  return () => {
    void queryClient.invalidateQueries({ queryKey: QUERY_KEYS.GET_CATEGORIES })
  }
}

export const useCategoriesQuery = () => {
  const { scope, requireScope } = useScope()

  return useQuery({
    queryKey: QUERY_KEYS.GET_CATEGORIES,
    queryFn: async () => {
      const rows = await vaultApi.getCategories()
      return Promise.all(rows.map((r) => openCategory(requireScope(), r)))
    },
    enabled: !!scope,
    retry: false,
  })
}

export const useCreateCategory = (
  onSuccess: () => void,
  onBindError: () => void
) => {
  const { requireScope } = useScope()
  const invalidateCategories = useInvalidateCategories()

  return useMutation({
    mutationFn: (request: CreateCategoryRequest) =>
      createCategory(requireScope(), request),
    onSuccess: () => {
      invalidateCategories()
      onSuccess()
    },
    onError: (err) => {
      if (!(err instanceof BindError)) return
      invalidateCategories()
      onBindError()
    },
  })
}

export const useEnsureDefaultCategory = () => {
  const { requireScope } = useScope()
  const invalidateCategories = useInvalidateCategories()

  return useMutation({
    mutationFn: () =>
      ensureDefaultCategory(
        requireScope().userId,
        async () => (await vaultApi.getCategories()).length,
        () => createCategory(requireScope(), DEFAULT_CATEGORY)
      ),
    onSuccess: (created) => {
      if (created) invalidateCategories()
    },
    onError: (err) => {
      if (err instanceof BindError) invalidateCategories()
    },
  })
}

export const useUpdateCategory = (onSuccess: () => void) => {
  const { requireScope } = useScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: UpdateCategoryRequest) => {
      const s = requireScope()
      const wire = await vaultApi.updateCategory({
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
    onSuccess: (category) => {
      queryClient.setQueryData(QUERY_KEYS.GET_CATEGORIES, (categories) =>
        categories?.map((c) => (c.id === category.id ? category : c))
      )
      onSuccess()
    },
  })
}

export const useDeleteCategory = (onSuccess: () => void) => {
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: vaultApi.deleteCategory,
    onSuccess: (_res, id) => {
      queryClient.setQueryData(QUERY_KEYS.GET_CATEGORIES, (categories) =>
        categories?.filter((c) => c.id !== id)
      )
      onSuccess()
    },
  })
}
