import { FormEvent, useState } from 'react'
import RecoverLayout from './RecoverLayout'
import { Button, Input } from '@/components/commons'

type KeyStepProps = {
  onSubmit: (typed: string) => Promise<boolean>
  onBack: () => void
}

const KeyStep = ({ onSubmit, onBack }: KeyStepProps) => {
  const [typed, setTyped] = useState('')
  const [error, setError] = useState<string>()
  const [isBusy, setIsBusy] = useState(false)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!typed.trim() || isBusy) return
    setIsBusy(true)
    setError(undefined)
    try {
      if (!(await onSubmit(typed))) {
        setError("That recovery key doesn't open this vault.")
      }
    } catch {
      setError(
        "Couldn't check your recovery key. Reload the page and try again."
      )
    } finally {
      setIsBusy(false)
    }
  }

  return (
    <RecoverLayout step={1} title='Use your recovery key' onBack={onBack}>
      <p className='text-app-default'>
        Enter the recovery key you saved when you set up Vault.
      </p>

      <form onSubmit={handleSubmit} className='flex flex-col gap-y-3'>
        <label htmlFor='recover-recovery-key' className='text-app-default'>
          Recovery key
        </label>
        <Input
          id='recover-recovery-key'
          type='text'
          autoComplete='off'
          autoCapitalize='characters'
          autoCorrect='off'
          spellCheck={false}
          autoFocus
          className='font-mono'
          placeholder='K7QF-2M9X-HB4T-W8RN-5CJD-...'
          value={typed}
          onChange={(e) => {
            setTyped(e.target.value)
            setError(undefined)
          }}
        />
        {error && (
          <p role='alert' className='text-app-danger text-sm'>
            {error}
          </p>
        )}
        <p className='rounded-md bg-slate-200 p-3 text-sm text-slate-700'>
          Lost this key too? Your data can&apos;t be recovered. Vault never had
          a copy of your keys.
        </p>
        <Button
          type='submit'
          className='mt-2 w-full'
          disabled={!typed.trim() || isBusy}
          isLoading={isBusy}
        >
          Continue
        </Button>
      </form>
    </RecoverLayout>
  )
}

export default KeyStep
