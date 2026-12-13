import { FormEvent, useState } from 'react'
import SetupLayout from './SetupLayout'
import { isAccepted } from './strength'
import StrengthMeter from './StrengthMeter'
import { useScore } from './useScore'
import { Button, FormItem, Input } from '@/components/commons'

type PasswordStepProps = {
  onContinue: (password: string) => Promise<void>
}

const PasswordStep = ({ onContinue }: PasswordStepProps) => {
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [isBusy, setIsBusy] = useState(false)

  const score = useScore(password)
  const accepted = isAccepted(score)
  const matches = password === confirm
  const canContinue = accepted && matches && !isBusy

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!canContinue) return
    setIsBusy(true)
    try {
      await onContinue(password)
    } finally {
      setIsBusy(false)
    }
  }

  return (
    <SetupLayout step={1} title='Create a master password'>
      <p className='text-app-default'>
        This unlocks your vault. It&apos;s separate from your sign-in password,
        and Vault never sees it.
      </p>

      <form onSubmit={(e) => void handleSubmit(e)} className='flex flex-col'>
        <FormItem
          label='Master password'
          htmlFor='master-password'
          error={
            password && !accepted
              ? 'Too weak. Add more words or characters.'
              : ''
          }
          status={accepted ? 'Strong password.' : ''}
        >
          <Input
            id='master-password'
            type='password'
            autoComplete='new-password'
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
          <StrengthMeter score={score} hasPassword={!!password} />
        </FormItem>

        <FormItem
          label='Confirm master password'
          htmlFor='confirm-master-password'
          error={
            accepted && confirm && !matches ? "Passwords don't match." : ''
          }
        >
          <Input
            id='confirm-master-password'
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
          disabled={!canContinue}
          isLoading={isBusy}
        >
          Continue
        </Button>
      </form>
    </SetupLayout>
  )
}

export default PasswordStep
