import { useState } from 'react'
import { useAuth } from '@clerk/clerk-react'
import { RiLoader4Line } from 'react-icons/ri'
import { Navigate } from 'react-router'
import ConfirmStep from './ConfirmStep'
import PasswordStep from './PasswordStep'
import RecoveryKeyStep from './RecoveryKeyStep'
import {
  KeyBundle,
  RecoveryKey,
  createKeyBundle,
  formatRecoveryKey,
} from '@/crypto'
import useKeys from '@/hooks/queries/useKeys'
import { Route } from '@/utils/constants/enums'

type Created = { bundle: KeyBundle; recoveryKey: RecoveryKey }

type Step = 'password' | 'show' | 'confirm'

const Setup = () => {
  const { isLoaded, isSignedIn } = useAuth()
  const { useGetKeysQuery, useCreateKeysMutation } = useKeys()
  const keys = useGetKeysQuery()
  const createKeys = useCreateKeysMutation()
  const [step, setStep] = useState<Step>('password')
  const [created, setCreated] = useState<Created>()

  if (isLoaded && !isSignedIn) return <Navigate to={Route.DASHBOARD} replace />
  if (keys.isSuccess && keys.data) {
    return <Navigate to={Route.DASHBOARD} replace />
  }
  if (!keys.isSuccess) {
    return (
      <div className='flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  const handlePassword = async (password: string) => {
    const { bundle, recoveryKey } = await createKeyBundle(password)
    setCreated({ bundle, recoveryKey })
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
      hasSaveError={createKeys.isError}
      onBack={() => setStep('show')}
      onFinish={() => createKeys.mutate(created.bundle)}
    />
  )
}

export default Setup
