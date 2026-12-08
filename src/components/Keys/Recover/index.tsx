import { useState } from 'react'
import { useAuth } from '@clerk/clerk-react'
import { RiLoader4Line } from 'react-icons/ri'
import { Navigate, useNavigate, useSearchParams } from 'react-router'
import KeyStep from './KeyStep'
import NewPasswordStep from './NewPasswordStep'
import { openRecoveryKey } from './recoveryKey'
import { KeysLoadFailed } from '@/components/commons'
import { safeNext, unlockPath } from '@/components/Keys/Unlock/next'
import { useVaultKeyContext } from '@/contexts/useVaultKeyContext/context'
import { RecoveryKey, resetPasswordWithRecoveryKey } from '@/crypto'
import useKeys from '@/hooks/queries/useKeys'
import { Route } from '@/utils/constants/enums'

const Recover = () => {
  const { isLoaded, isSignedIn } = useAuth()
  const { unlock, vaultKey } = useVaultKeyContext()
  const { useGetKeysQuery, useUpdatePasswordMutation } = useKeys()
  const keys = useGetKeysQuery()
  const updatePassword = useUpdatePasswordMutation()
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const [recoveryKey, setRecoveryKey] = useState<RecoveryKey>()
  const next = safeNext(params.get('next'))
  const backToUnlock = () => navigate(unlockPath(next))

  if (isLoaded && !isSignedIn) return <Navigate to={Route.DASHBOARD} replace />
  if (keys.isError) return <KeysLoadFailed onRetry={() => keys.refetch()} />
  if (!keys.isSuccess) {
    return (
      <div className='bg-app-background flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }
  if (keys.data === null) return <Navigate to={Route.SETUP} replace />
  if (vaultKey) return <Navigate to={next} replace />

  const bundle = keys.data

  if (!recoveryKey) {
    return (
      <KeyStep
        onBack={backToUnlock}
        onSubmit={async (typed) => {
          const key = await openRecoveryKey(bundle, typed)
          if (key) setRecoveryKey(key)
          return key !== null
        }}
      />
    )
  }

  return (
    <NewPasswordStep
      onBack={() => setRecoveryKey(undefined)}
      onSubmit={async (password) => {
        const {
          passwordCopy,
          vaultKey: recovered,
          verifier,
        } = await resetPasswordWithRecoveryKey(bundle, recoveryKey, password)
        await updatePassword.mutateAsync({ ...passwordCopy, verifier })
        unlock(recovered)
      }}
    />
  )
}

export default Recover
