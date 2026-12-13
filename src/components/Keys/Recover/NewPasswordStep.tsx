import { FormEvent, useState } from 'react'
import RecoverLayout from './RecoverLayout'
import { Button, FormItem, Input } from '@/components/commons'
import { isAccepted } from '@/components/Keys/Setup/strength'
import StrengthMeter from '@/components/Keys/Setup/StrengthMeter'
import { useScore } from '@/components/Keys/Setup/useScore'
import { useToastContext } from '@/contexts/useToastContext/context'

type NewPasswordStepProps = {
  onSubmit: (password: string) => Promise<void>
  onBack: () => void
}

const NewPasswordStep = ({ onSubmit, onBack }: NewPasswordStepProps) => {
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [isBusy, setIsBusy] = useState(false)
  const { toast } = useToastContext()

  const score = useScore(password)
  const accepted = isAccepted(score)
  const matches = password === confirm
  const canSave = accepted && matches && !isBusy

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!canSave) return
    setIsBusy(true)
    try {
      await onSubmit(password)
    } catch {
      toast.error("Couldn't save your new password. Try again.")
    } finally {
      setIsBusy(false)
    }
  }

  return (
    <RecoverLayout step={2} title='Set a new master password' onBack={onBack}>
      <p className='text-sm text-slate-500'>
        Your recovery key stays the same. Your items aren&apos;t touched.
      </p>

      <form onSubmit={(e) => void handleSubmit(e)} className='flex flex-col'>
        <FormItem
          label='New master password'
          htmlFor='recover-new-password'
          error={
            password && !accepted
              ? 'Too weak. Add more words or characters.'
              : ''
          }
          status={accepted ? 'Strong password.' : ''}
        >
          <Input
            id='recover-new-password'
            type='password'
            autoComplete='new-password'
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
          <StrengthMeter score={score} hasPassword={!!password} />
        </FormItem>

        <FormItem
          label='Confirm new master password'
          htmlFor='recover-confirm-password'
          error={
            accepted && confirm && !matches ? "Passwords don't match." : ''
          }
        >
          <Input
            id='recover-confirm-password'
            type='password'
            autoComplete='new-password'
            placeholder='Type it again'
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
          />
        </FormItem>

        <Button
          type='submit'
          className='mt-4 w-full'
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
