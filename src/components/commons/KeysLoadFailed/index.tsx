import { useClerk } from '@clerk/react'
import { RiLogoutBoxRLine } from 'react-icons/ri'
import Button from '@/components/commons/Button'
import { ButtonVariant } from '@/components/commons/Button/types'

type KeysLoadFailedProps = {
  onRetry: () => void
}

const KeysLoadFailed = ({ onRetry }: KeysLoadFailedProps) => {
  const { signOut } = useClerk()

  return (
    <div className='bg-app-background flex min-h-[100dvh] w-full justify-center'>
      <div className='flex min-h-[100dvh] w-full max-w-md flex-col gap-y-4 px-6 py-4'>
        <h1 className='text-app-default mt-12 text-2xl font-semibold'>
          Couldn&apos;t load your keys
        </h1>
        <Button type='button' className='w-full' onClick={onRetry}>
          Retry
        </Button>
        <div className='grow' />
        <Button
          type='button'
          variant={ButtonVariant.LINK}
          className='self-center text-slate-500'
          onClick={() => void signOut()}
          icon={<RiLogoutBoxRLine className='h-5 w-5' />}
        >
          Sign out
        </Button>
      </div>
    </div>
  )
}

export default KeysLoadFailed
