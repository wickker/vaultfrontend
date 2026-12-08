import { PropsWithChildren } from 'react'
import { RiLoader4Line } from 'react-icons/ri'
import { Location, Navigate, useLocation } from 'react-router'
import KeysLoadFailed from '../KeysLoadFailed'
import EnsureDefaultCategory from './EnsureDefaultCategory'
import { AppLocation } from '@/@types/commons'
import MigrationGate from '@/components/Keys/Migration/MigrationGate'
import { unlockPath } from '@/components/Keys/Unlock/next'
import { useVaultKeyContext } from '@/contexts/useVaultKeyContext/context'
import useKeys from '@/hooks/queries/useKeys'
import { Route } from '@/utils/constants/enums'

const KeysRequired = ({ children }: PropsWithChildren) => {
  const { useGetKeysQuery } = useKeys()
  const keys = useGetKeysQuery()
  const { vaultKey } = useVaultKeyContext()
  const location: Location<AppLocation | undefined> = useLocation()

  if (keys.isSuccess && keys.data === null) {
    return <Navigate to={Route.SETUP} replace />
  }

  if (keys.isError) return <KeysLoadFailed onRetry={() => keys.refetch()} />

  if (!keys.isSuccess) {
    return (
      <div className='bg-app-background flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  if (!vaultKey) {
    const { pathname, search, hash } =
      location.state?.previousLocation ?? location
    return <Navigate to={unlockPath(`${pathname}${search}${hash}`)} replace />
  }

  return (
    <>
      <EnsureDefaultCategory />
      <MigrationGate>{children}</MigrationGate>
    </>
  )
}

export default KeysRequired
