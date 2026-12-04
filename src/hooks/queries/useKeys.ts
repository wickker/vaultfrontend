import { useAuth } from '@clerk/clerk-react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import axios from 'axios'
import { KeyBundle } from '@/crypto'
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
      onSuccess: (bundle: KeyBundle) => {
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
      onSuccess: (bundle: KeyBundle) => {
        queryClient.setQueryData(queryKey, bundle)
      },
    })

  return { useCreateKeysMutation, useGetKeysQuery, useUpdatePasswordMutation }
}

export default useKeys
