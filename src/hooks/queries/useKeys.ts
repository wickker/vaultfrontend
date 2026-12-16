import { useAuth } from '@clerk/clerk-react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import axios from 'axios'
import { StoredKeyBundle } from '@/@types/keys'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'

const useKeysQueryKey = () => {
  const { userId } = useAuth()
  return QUERY_KEYS.GET_KEYS(userId)
}

export const useKeysQuery = () => {
  const { isLoaded, userId } = useAuth()
  const queryKey = useKeysQueryKey()

  return useQuery({
    queryKey,
    queryFn: vaultApi.getKeys,
    enabled: isLoaded && !!userId,
    retry: false,
    staleTime: Infinity,
  })
}

export const useCreateKeys = () => {
  const queryClient = useQueryClient()
  const queryKey = useKeysQueryKey()

  return useMutation({
    mutationFn: vaultApi.createKeys,
    meta: { silent: true },
    onSuccess: (bundle: StoredKeyBundle) => {
      queryClient.setQueryData(queryKey, bundle)
    },
    onError: (err) => {
      if (axios.isAxiosError(err) && err.response?.status === 409)
        void queryClient.invalidateQueries({ queryKey })
    },
  })
}

export const useUpdatePassword = () => {
  const queryClient = useQueryClient()
  const queryKey = useKeysQueryKey()

  return useMutation({
    mutationFn: vaultApi.updatePassword,
    meta: { silent: true },
    onSuccess: (bundle: StoredKeyBundle) => {
      queryClient.setQueryData(queryKey, bundle)
    },
  })
}

export const useSetKeyVerifier = () => {
  const queryClient = useQueryClient()
  const queryKey = useKeysQueryKey()

  return useMutation({
    mutationFn: vaultApi.setKeyVerifier,
    onSuccess: () => {
      queryClient.setQueryData<StoredKeyBundle | null>(queryKey, (bundle) =>
        bundle ? { ...bundle, has_verifier: true } : bundle
      )
    },
  })
}
