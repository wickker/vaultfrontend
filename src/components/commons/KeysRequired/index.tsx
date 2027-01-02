import { PropsWithChildren } from 'react'
import { RiLoader4Line } from 'react-icons/ri'
import { Navigate, useLocation } from 'react-router'
import EnsureDefaultCategory from './EnsureDefaultCategory'
import KeysLoadFailed from '@/components/commons/KeysLoadFailed'
import { unlockPath } from '@/components/Keys/Unlock/next'
import { useVaultKeyContext } from '@/contexts/useVaultKeyContext/context'
import { useKeysQuery } from '@/hooks/queries/useKeys'
import { previousLocationOf } from '@/hooks/useModal'
import { Route } from '@/utils/constants/enums'

const KeysRequired = ({ children }: PropsWithChildren) => {
  const keys = useKeysQuery()
  const { vaultKey } = useVaultKeyContext()
  const location = useLocation()

  if (keys.isSuccess && keys.data === null) {
    return <Navigate to={Route.SETUP} replace />
  }

  if (keys.isError)
    return <KeysLoadFailed onRetry={() => void keys.refetch()} />

  if (!keys.isSuccess) {
    return (
      <div className='bg-app-background flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  if (!vaultKey) {
    const { pathname, search, hash } =
      previousLocationOf(location.state) ?? location
    return <Navigate to={unlockPath(`${pathname}${search}${hash}`)} replace />
  }

  return (
    <>
      <EnsureDefaultCategory />
      {children}
    </>
  )
}

export default KeysRequired
