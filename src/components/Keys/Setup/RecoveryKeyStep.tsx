import { useState } from 'react'
import { RiDownload2Line, RiFileCopyLine } from 'react-icons/ri'
import SetupLayout from './SetupLayout'
import { Button } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import { useToastContext } from '@/contexts/useToastContext/context'

type RecoveryKeyStepProps = {
  recoveryKey: string
  onContinue: () => void
}

const RecoveryKeyStep = ({ recoveryKey, onContinue }: RecoveryKeyStepProps) => {
  const [saved, setSaved] = useState(false)
  const { toast } = useToastContext()

  const handleCopy = async () => {
    await navigator.clipboard.writeText(recoveryKey)
    toast.success('Recovery key copied.')
  }

  const handleDownload = () => {
    const url = URL.createObjectURL(
      new Blob([`Vault recovery key\n\n${recoveryKey}\n`], {
        type: 'text/plain',
      })
    )
    const link = document.createElement('a')
    link.href = url
    link.download = 'vault-recovery-key.txt'
    link.click()
    URL.revokeObjectURL(url)
  }

  return (
    <SetupLayout step={2} title='Save your recovery key'>
      <p className='text-app-default'>
        If you forget your master password,{' '}
        <strong className='font-semibold'>
          this key is the only way back in.
        </strong>{' '}
        Vault can&apos;t reset it for you.
      </p>

      <p
        data-testid='recovery-key'
        className='text-app-default rounded-md bg-white p-4 text-center font-mono text-lg break-words'
      >
        {recoveryKey}
      </p>

      <div className='flex justify-between gap-x-3'>
        <Button
          type='button'
          variant={ButtonVariant.SECONDARY}
          onClick={() => void handleCopy()}
          icon={<RiFileCopyLine className='h-5 w-5' />}
        >
          Copy
        </Button>
        <Button
          type='button'
          variant={ButtonVariant.SECONDARY}
          onClick={handleDownload}
          icon={<RiDownload2Line className='h-5 w-5' />}
        >
          Download .txt
        </Button>
      </div>

      <p className='rounded-md bg-amber-100 p-3 text-sm text-amber-900'>
        Store it somewhere other than this device, such as a printout or a
        different password manager.
      </p>

      <div className='flex items-center gap-x-2'>
        <input
          id='saved-recovery-key'
          type='checkbox'
          className='h-4 w-4'
          checked={saved}
          onChange={(e) => setSaved(e.target.checked)}
        />
        <label htmlFor='saved-recovery-key' className='text-app-default'>
          I&apos;ve saved my recovery key
        </label>
      </div>

      <Button
        type='button'
        className='w-full'
        disabled={!saved}
        onClick={onContinue}
      >
        Continue
      </Button>
    </SetupLayout>
  )
}

export default RecoveryKeyStep
