import { useState } from 'react'
import { useAuth } from '@clerk/clerk-react'
import axios from 'axios'
import { RiLoader4Line } from 'react-icons/ri'
import { Navigate } from 'react-router'
import ConfirmStep from './ConfirmStep'
import PasswordStep from './PasswordStep'
import RecoveryKeyStep from './RecoveryKeyStep'
import { KeysLoadFailed } from '@/components/commons'
import { useToastContext } from '@/contexts/useToastContext/context'
import { useVaultKeyContext } from '@/contexts/useVaultKeyContext/context'
import {
  KeyBundle,
  KeyVerifier,
  RecoveryKey,
  VaultKey,
  createKeyBundle,
  formatRecoveryKey,
} from '@/crypto'
import useKeys from '@/hooks/queries/useKeys'
import { Route } from '@/utils/constants/enums'

type Created = {
  bundle: KeyBundle
  recoveryKey: RecoveryKey
  vaultKey: VaultKey
  verifier: KeyVerifier
}

type Step = 'password' | 'show' | 'confirm'

const Setup = () => {
  const { isLoaded, isSignedIn } = useAuth()
  const { useGetKeysQuery, useCreateKeysMutation } = useKeys()
  const keys = useGetKeysQuery()
  const createKeys = useCreateKeysMutation()
  const { unlock } = useVaultKeyContext()
  const { toast } = useToastContext()
  const [step, setStep] = useState<Step>('password')
  const [created, setCreated] = useState<Created>()

  if (isLoaded && !isSignedIn) return <Navigate to={Route.DASHBOARD} replace />
  if (keys.isSuccess && keys.data) {
    const conflict =
      axios.isAxiosError(createKeys.error) &&
      createKeys.error.response?.status === 409
    return (
      <Navigate
        to={conflict ? Route.UNLOCK : Route.DASHBOARD}
        state={conflict ? { notice: 'keys-exist' } : undefined}
        replace
      />
    )
  }
  if (keys.isError) return <KeysLoadFailed onRetry={() => keys.refetch()} />
  if (!keys.isSuccess) {
    return (
      <div className='bg-app-background flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  const handlePassword = async (password: string) => {
    setCreated(await createKeyBundle(password))
    setStep('show')
  }

  if (step === 'password' || !created) {
    return <PasswordStep onContinue={handlePassword} />
  }

  if (step === 'show') {
    return (
      <RecoveryKeyStep
        recoveryKey={formatRecoveryKey(created.recoveryKey)}
        onContinue={() => setStep('confirm')}
      />
    )
  }

  return (
    <ConfirmStep
      recoveryKey={created.recoveryKey}
      isSaving={createKeys.isPending}
      onBack={() => setStep('show')}
      onFinish={() =>
        createKeys.mutate(
          { ...created.bundle, verifier: created.verifier },
          {
            onSuccess: () => unlock(created.vaultKey),
            onError: (err) => {
              if (axios.isAxiosError(err) && err.response?.status === 409)
                return
              toast.error("Couldn't save your keys. Try again.")
            },
          }
        )
      }
    />
  )
}

export default Setup
