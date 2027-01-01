import { FormEvent, useState } from 'react'
import RecoverLayout from './RecoverLayout'
import { Button, FormItem, Input } from '@/components/commons'
import { useToastContext } from '@/contexts/useToastContext/context'

type KeyStepProps = {
  onSubmit: (typedRecoveryKey: string) => Promise<boolean>
  onBack: () => void
}

const KeyStep = ({ onSubmit, onBack }: KeyStepProps) => {
  const [typedRecoveryKey, setTypedRecoveryKey] = useState('')
  const [error, setError] = useState<string>()
  const [isBusy, setIsBusy] = useState(false)
  const { toast } = useToastContext()

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!typedRecoveryKey.trim() || isBusy) return
    setIsBusy(true)
    setError(undefined)
    try {
      if (!(await onSubmit(typedRecoveryKey))) {
        setError("That recovery key doesn't open this vault.")
      }
    } catch {
      toast.error(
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

      <p className='rounded-md bg-slate-200 p-3 text-sm text-slate-700'>
        Lost this key too? Your data can&apos;t be recovered.
      </p>

      <form onSubmit={(e) => void handleSubmit(e)} className='flex flex-col'>
        <FormItem label='Recovery key' error={error}>
          <Input
            type='text'
            autoComplete='off'
            autoCapitalize='characters'
            autoCorrect='off'
            spellCheck={false}
            className='font-mono'
            placeholder='K7QF-2M9X-HB4T-W8RN-5CJD-...'
            value={typedRecoveryKey}
            onChange={(e) => {
              setTypedRecoveryKey(e.target.value)
              setError(undefined)
            }}
          />
        </FormItem>
        <Button
          type='submit'
          className='mt-4 w-full'
          disabled={!typedRecoveryKey.trim() || isBusy}
          isLoading={isBusy}
        >
          Continue
        </Button>
      </form>
    </RecoverLayout>
  )
}

export default KeyStep
