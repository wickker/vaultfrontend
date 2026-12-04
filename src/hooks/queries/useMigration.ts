import { useAuth } from '@clerk/clerk-react'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import useAxiosConfig from '@/hooks/useAxiosConfig'
import useScope from '@/hooks/useScope'
import vaultApi from '@/services'
import { GetItemsOrderBy } from '@/utils/constants/enums'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import { MigrationApi } from '@/utils/functions/migration'

const useMigration = () => {
  const { initConfig } = useAxiosConfig()
  const { userId } = useAuth()
  const { scope } = useScope()
  const queryClient = useQueryClient()

  const useMigrationStatusQuery = () =>
    useQuery({
      queryKey: QUERY_KEYS.GET_MIGRATION_STATUS(userId),
      queryFn: vaultApi.getMigrationStatus(initConfig()),
      enabled: !!scope,
      retry: false,
      staleTime: Infinity,
    })

  const useMigrationHandled = () => {
    const queryKey = QUERY_KEYS.MIGRATION_HANDLED(userId)
    const { data } = useQuery({
      queryKey,
      queryFn: () => false,
      initialData: false,
      staleTime: Infinity,
    })
    return {
      handled: data,
      markHandled: () => queryClient.setQueryData(queryKey, true),
    }
  }

  const migrationApi: MigrationApi = {
    getCategories: () => vaultApi.getCategories(initConfig())(),
    getItems: () =>
      vaultApi.getItems(initConfig({ order_by: GetItemsOrderBy.NAME_ASC }))(),
    getRecordsByItem: (itemId) =>
      vaultApi.getRecordsByItem(initConfig({ itemId }))(),
    updateCategory: (request) => vaultApi.updateCategory(initConfig())(request),
    updateItem: (request) => vaultApi.updateItem(initConfig())(request),
    updateRecord: (request) => vaultApi.updateRecord(initConfig())(request),
  }

  return { migrationApi, useMigrationHandled, useMigrationStatusQuery }
}

export default useMigration
