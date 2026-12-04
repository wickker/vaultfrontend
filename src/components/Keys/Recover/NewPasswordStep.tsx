import { FormEvent, useState } from 'react'
import RecoverLayout from './RecoverLayout'
import { Button, Input } from '@/components/commons'
import { isAccepted } from '@/components/Keys/Setup/strength'
import StrengthMeter from '@/components/Keys/Setup/StrengthMeter'
import { useScore } from '@/components/Keys/Setup/useScore'

type NewPasswordStepProps = {
  onSubmit: (password: string) => Promise<void>
  onBack: () => void
}

const NewPasswordStep = ({ onSubmit, onBack }: NewPasswordStepProps) => {
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [isBusy, setIsBusy] = useState(false)
  const [failed, setFailed] = useState(false)

  const score = useScore(password)
  const accepted = isAccepted(score)
  const matches = password === confirm
  const canSave = accepted && matches && !isBusy

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!canSave) return
    setIsBusy(true)
    setFailed(false)
    try {
      await onSubmit(password)
    } catch {
      setFailed(true)
    } finally {
      setIsBusy(false)
    }
  }

  return (
    <RecoverLayout step={2} title='Set a new master password' onBack={onBack}>
      <p role='status' className='text-sm text-green-700'>
        Recovery key accepted.
      </p>

      <form onSubmit={handleSubmit} className='flex flex-col gap-y-3'>
        <label htmlFor='recover-new-password' className='text-app-default'>
          New master password
        </label>
        <Input
          id='recover-new-password'
          type='password'
          autoComplete='new-password'
          autoFocus
          value={password}
          onChange={(e) => setPassword(e.target.value)}
        />
        <StrengthMeter score={score} />
        {password && !accepted && (
          <p role='alert' className='text-app-danger text-sm'>
            Too weak. Add more words or characters.
          </p>
        )}

        <label htmlFor='recover-confirm-password' className='text-app-default'>
          Confirm new master password
        </label>
        <Input
          id='recover-confirm-password'
          type='password'
          autoComplete='new-password'
          placeholder='Type it again'
          value={confirm}
          onChange={(e) => setConfirm(e.target.value)}
        />
        {accepted && confirm && !matches && (
          <p role='alert' className='text-app-danger text-sm'>
            Passwords don&apos;t match.
          </p>
        )}
        {failed && !(password && !accepted) && (
          <p role='alert' className='text-app-danger text-sm'>
            Couldn&apos;t save your new password. Try again.
          </p>
        )}

        <p className='text-sm text-slate-500'>
          Your recovery key stays the same. Your items aren&apos;t touched.
        </p>

        <Button
          type='submit'
          className='mt-2 w-full'
          disabled={!canSave}
          isLoading={isBusy}
        >
          Save and unlock
        </Button>
      </form>
    </RecoverLayout>
  )
}

export default NewPasswordStep
