import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  CreateCategoryRequest,
  UpdateCategoryRequest,
} from '@/@types/categories'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import useEncryptionScope from '@/hooks/useEncryptionScope'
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
  EncryptionScope,
  sealField,
} from '@/utils/functions/rows'

const createCategory = async (
  encryptionScope: EncryptionScope,
  request: CreateCategoryRequest
) => {
  const bound = await createThenBind(
    async () =>
      vaultApi.createCategory({
        name: await sealField(
          encryptionScope,
          'categories',
          'pending',
          'name',
          request.name
        ),
        color: request.color,
        enc_version: CLIENT_ENC_VERSION,
      }),
    async (id) =>
      vaultApi.updateCategory({
        id,
        name: await sealField(
          encryptionScope,
          'categories',
          id,
          'name',
          request.name
        ),
        color: request.color,
        enc_version: CLIENT_ENC_VERSION,
      })
  )
  return openCategory(encryptionScope, bound)
}

const useInvalidateCategories = () => {
  const queryClient = useQueryClient()
  return () => {
    void queryClient.invalidateQueries({ queryKey: QUERY_KEYS.GET_CATEGORIES })
  }
}

export const useCategoriesQuery = () => {
  const { encryptionScope, requireEncryptionScope } = useEncryptionScope()

  return useQuery({
    queryKey: QUERY_KEYS.GET_CATEGORIES,
    queryFn: async () => {
      const rows = await vaultApi.getCategories()
      return Promise.all(
        rows.map((r) => openCategory(requireEncryptionScope(), r))
      )
    },
    enabled: !!encryptionScope,
    retry: false,
  })
}

export const useCreateCategory = (
  onSuccess: () => void,
  onBindError: () => void
) => {
  const { requireEncryptionScope } = useEncryptionScope()
  const invalidateCategories = useInvalidateCategories()

  return useMutation({
    mutationFn: (request: CreateCategoryRequest) =>
      createCategory(requireEncryptionScope(), request),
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
  const { requireEncryptionScope } = useEncryptionScope()
  const invalidateCategories = useInvalidateCategories()

  return useMutation({
    mutationFn: () =>
      ensureDefaultCategory(
        requireEncryptionScope().userId,
        async () => (await vaultApi.getCategories()).length,
        () => createCategory(requireEncryptionScope(), DEFAULT_CATEGORY)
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
  const { requireEncryptionScope } = useEncryptionScope()
  const queryClient = useQueryClient()

  return useMutation({
    mutationFn: async (request: UpdateCategoryRequest) => {
      const encryptionScope = requireEncryptionScope()
      const wire = await vaultApi.updateCategory({
        id: request.id,
        name: await sealField(
          encryptionScope,
          'categories',
          request.id,
          'name',
          request.name
        ),
        color: request.color,
        enc_version: CLIENT_ENC_VERSION,
      })
      return openCategory(encryptionScope, wire)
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
