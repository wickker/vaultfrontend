import { PropsWithChildren } from 'react'
import { useClerk } from '@clerk/clerk-react'
import { RiLogoutBoxRLine } from 'react-icons/ri'
import { Button } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'

type SetupLayoutProps = {
  step: 1 | 2 | 3
  title: string
} & PropsWithChildren

const SetupLayout = ({ step, title, children }: SetupLayoutProps) => {
  const { signOut } = useClerk()

  return (
    <div className='bg-app-background flex min-h-[100dvh] w-full justify-center'>
      <div className='flex w-full max-w-md flex-col gap-y-4 px-6 py-4'>
        <div className='flex justify-end'>
          <Button
            type='button'
            variant={ButtonVariant.LINK}
            className='-mr-4'
            onClick={() => signOut()}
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
