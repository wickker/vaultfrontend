import { FormEvent, useState } from 'react'
import { matchesRecoveryKey } from './confirm'
import SetupLayout from './SetupLayout'
import { Button, Input } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import { RecoveryKey } from '@/crypto'

type ConfirmStepProps = {
  recoveryKey: RecoveryKey
  isSaving: boolean
  hasSaveError: boolean
  onBack: () => void
  onFinish: () => void
}

const ConfirmStep = ({
  recoveryKey,
  isSaving,
  hasSaveError,
  onBack,
  onFinish,
}: ConfirmStepProps) => {
  const [typed, setTyped] = useState('')
  const [mismatch, setMismatch] = useState(false)

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    if (!matchesRecoveryKey(typed, recoveryKey)) {
      setMismatch(true)
      return
    }
    onFinish()
  }

  return (
    <SetupLayout step={3} title='Confirm your recovery key'>
      <p className='text-app-default'>
        Type the key you just saved. Dashes, spaces and case don&apos;t matter.
      </p>

      <form onSubmit={handleSubmit} className='flex flex-col gap-y-3'>
        <label htmlFor='recovery-key-input' className='text-app-default'>
          Recovery key
        </label>
        <Input
          id='recovery-key-input'
          type='text'
          autoComplete='off'
          autoCapitalize='characters'
          autoCorrect='off'
          spellCheck={false}
          className='font-mono'
          value={typed}
          onChange={(e) => {
            setTyped(e.target.value)
            setMismatch(false)
          }}
        />
        {mismatch && (
          <p role='alert' className='text-app-danger text-sm'>
            That doesn&apos;t match. Go back to see the key again.
          </p>
        )}
        {hasSaveError && !mismatch && (
          <p role='alert' className='text-app-danger text-sm'>
            Couldn&apos;t save your keys. Try again.
          </p>
        )}

        <Button
          type='button'
          variant={ButtonVariant.LINK}
          className='self-center'
          onClick={onBack}
        >
          Back to the key
        </Button>

        <Button
          type='submit'
          className='mt-4 w-full'
          disabled={isSaving}
          isLoading={isSaving}
        >
          Finish setup
        </Button>
      </form>
    </SetupLayout>
  )
}

export default ConfirmStep
