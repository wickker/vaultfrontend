import { useState } from 'react'
import { useAuth } from '@clerk/react'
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
import { useCreateKeys, useKeysQuery } from '@/hooks/queries/useKeys'
import { Route } from '@/utils/constants/enums'

type NewVaultKeys = {
  bundle: KeyBundle
  recoveryKey: RecoveryKey
  vaultKey: VaultKey
  verifier: KeyVerifier
}

type Step = 'password' | 'show' | 'confirm'

const Setup = () => {
  const { isLoaded, isSignedIn } = useAuth()
  const keys = useKeysQuery()
  const createKeys = useCreateKeys()
  const { unlock } = useVaultKeyContext()
  const { toast } = useToastContext()
  const [step, setStep] = useState<Step>('password')
  const [newVaultKeys, setNewVaultKeys] = useState<NewVaultKeys>()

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
  if (keys.isError)
    return <KeysLoadFailed onRetry={() => void keys.refetch()} />
  if (!keys.isSuccess) {
    return (
      <div className='bg-app-background flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  const handlePassword = async (password: string) => {
    setNewVaultKeys(await createKeyBundle(password))
    setStep('show')
  }

  if (step === 'password' || !newVaultKeys) {
    return <PasswordStep onContinue={handlePassword} />
  }

  if (step === 'show') {
    return (
      <RecoveryKeyStep
        recoveryKey={formatRecoveryKey(newVaultKeys.recoveryKey)}
        onContinue={() => setStep('confirm')}
      />
    )
  }

  return (
    <ConfirmStep
      recoveryKey={newVaultKeys.recoveryKey}
      isSaving={createKeys.isPending}
      onBack={() => setStep('show')}
      onFinish={() =>
        createKeys.mutate(
          { ...newVaultKeys.bundle, verifier: newVaultKeys.verifier },
          {
            onSuccess: () => unlock(newVaultKeys.vaultKey),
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
