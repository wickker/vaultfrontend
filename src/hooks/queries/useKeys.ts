import { useAuth } from '@clerk/clerk-react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import axios from 'axios'
import { StoredKeyBundle } from '@/@types/keys'
import useAxiosConfig from '@/hooks/useAxiosConfig'
import vaultApi from '@/services'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'

const useKeys = () => {
  const { initConfig } = useAxiosConfig()
  const { isLoaded, userId } = useAuth()
  const queryClient = useQueryClient()
  const queryKey = QUERY_KEYS.GET_KEYS(userId)

  const useGetKeysQuery = () =>
    useQuery({
      queryKey,
      queryFn: vaultApi.getKeys(initConfig()),
      enabled: isLoaded && !!userId,
      retry: false,
      staleTime: Infinity,
    })

  const useCreateKeysMutation = () =>
    useMutation({
      mutationFn: vaultApi.createKeys(initConfig()),
      meta: { silent: true },
      onSuccess: (bundle: StoredKeyBundle) => {
        queryClient.setQueryData(queryKey, bundle)
      },
      onError: (err) => {
        if (axios.isAxiosError(err) && err.response?.status === 409)
          queryClient.invalidateQueries({ queryKey })
      },
    })

  const useUpdatePasswordMutation = () =>
    useMutation({
      mutationFn: vaultApi.updatePassword(initConfig()),
      meta: { silent: true },
      onSuccess: (bundle: StoredKeyBundle) => {
        queryClient.setQueryData(queryKey, bundle)
      },
    })

  const useSetVerifierMutation = () =>
    useMutation({
      mutationFn: vaultApi.setKeyVerifier(initConfig()),
      onSuccess: () => {
        queryClient.setQueryData<StoredKeyBundle | null>(queryKey, (bundle) =>
          bundle ? { ...bundle, has_verifier: true } : bundle
        )
      },
    })

  return {
    useCreateKeysMutation,
    useGetKeysQuery,
    useSetVerifierMutation,
    useUpdatePasswordMutation,
  }
}

export default useKeys
