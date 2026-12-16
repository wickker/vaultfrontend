import { PropsWithChildren } from 'react'
import { useClerk } from '@clerk/clerk-react'
import { IoChevronBack } from 'react-icons/io5'
import { RiLogoutBoxRLine } from 'react-icons/ri'
import { Button } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'

type SetupLayoutProps = {
  step: 1 | 2 | 3
  title: string
  onBack?: () => void
} & PropsWithChildren

const SetupLayout = ({ step, title, onBack, children }: SetupLayoutProps) => {
  const { signOut } = useClerk()

  return (
    <div className='bg-app-background flex min-h-[100dvh] w-full justify-center'>
      <div className='flex w-full max-w-md flex-col gap-y-4 px-6 py-4'>
        <div className='flex h-10 items-center'>
          {onBack && (
            <Button
              type='button'
              aria-label='Back'
              icon={<IoChevronBack className='h-5 w-5' />}
              className='rounded-full p-2'
              variant={ButtonVariant.SECONDARY}
              onClick={onBack}
            />
          )}
          <Button
            type='button'
            variant={ButtonVariant.LINK}
            className='-mr-4 ml-auto'
            onClick={() => void signOut()}
            icon={<RiLogoutBoxRLine className='h-5 w-5' />}
          >
            Sign out
          </Button>
        </div>
        <p className='text-sm text-slate-500'>Step {step} of 3</p>
        <h1 className='text-app-default text-2xl font-semibold'>{title}</h1>
        {children}
      </div>
    </div>
  )
}

export default SetupLayout
