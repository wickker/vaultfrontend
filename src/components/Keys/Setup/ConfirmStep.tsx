import { FormEvent, useState } from 'react'
import { matchesRecoveryKey } from './confirm'
import SetupLayout from './SetupLayout'
import { Button, FormItem, Input } from '@/components/commons'
import { RecoveryKey } from '@/crypto'

type ConfirmStepProps = {
  recoveryKey: RecoveryKey
  isSaving: boolean
  onBack: () => void
  onFinish: () => void
}

const ConfirmStep = ({
  recoveryKey,
  isSaving,
  onBack,
  onFinish,
}: ConfirmStepProps) => {
  const [typedRecoveryKey, setTypedRecoveryKey] = useState('')
  const [mismatch, setMismatch] = useState(false)

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    if (!matchesRecoveryKey(typedRecoveryKey, recoveryKey)) {
      setMismatch(true)
      return
    }
    onFinish()
  }

  return (
    <SetupLayout step={3} title='Confirm your recovery key' onBack={onBack}>
      <p className='text-app-default'>
        Type the key you just saved. Dashes, spaces and case don&apos;t matter.
      </p>

      <form onSubmit={handleSubmit} className='flex flex-col'>
        <FormItem
          label='Recovery key'
          error={
            mismatch ? "That doesn't match. Go back to see the key again." : ''
          }
        >
          <Input
            type='text'
            autoComplete='off'
            autoCapitalize='characters'
            autoCorrect='off'
            spellCheck={false}
            className='font-mono'
            value={typedRecoveryKey}
            onChange={(e) => {
              setTypedRecoveryKey(e.target.value)
              setMismatch(false)
            }}
          />
        </FormItem>

        <Button
          type='submit'
          className='mt-4 w-full'
          disabled={!typedRecoveryKey.trim() || isSaving}
          isLoading={isSaving}
        >
          Finish setup
        </Button>
      </form>
    </SetupLayout>
  )
}

export default ConfirmStep
