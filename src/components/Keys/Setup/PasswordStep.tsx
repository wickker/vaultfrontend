import { FormEvent, useEffect, useMemo, useState } from 'react'
import SetupLayout from './SetupLayout'
import { Score, isAccepted, loadScorer } from './strength'
import StrengthMeter from './StrengthMeter'
import { Button, Input } from '@/components/commons'

type PasswordStepProps = {
  onContinue: (password: string) => Promise<void>
}

const PasswordStep = ({ onContinue }: PasswordStepProps) => {
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [scorer, setScorer] = useState<(password: string) => Score>()
  const [isBusy, setIsBusy] = useState(false)

  useEffect(() => {
    loadScorer().then((fn) => setScorer(() => fn))
  }, [])

  const score = useMemo<Score>(
    () => (scorer && password ? scorer(password) : 0),
    [scorer, password]
  )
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

      <form onSubmit={handleSubmit} className='flex flex-col gap-y-3'>
        <label htmlFor='master-password' className='text-app-default'>
          Master password
        </label>
        <Input
          id='master-password'
          type='password'
          autoComplete='new-password'
          value={password}
          onChange={(e) => setPassword(e.target.value)}
        />
        <StrengthMeter score={score} />
        {password && !accepted && (
          <p role='alert' className='text-app-danger text-sm'>
            Too weak. Add more words or characters.
          </p>
        )}
        {accepted && (
          <p role='status' className='text-sm text-green-700'>
            Strong password.
          </p>
        )}

        <label htmlFor='confirm-master-password' className='text-app-default'>
          Confirm master password
        </label>
        <Input
          id='confirm-master-password'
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
