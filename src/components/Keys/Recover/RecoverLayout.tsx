import { PropsWithChildren } from 'react'
import { IoChevronBack } from 'react-icons/io5'
import { Button } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'

type RecoverLayoutProps = {
  step: 1 | 2
  title: string
  onBack: () => void
} & PropsWithChildren

const RecoverLayout = ({
  step,
  title,
  onBack,
  children,
}: RecoverLayoutProps) => (
  <div className='bg-app-background flex min-h-[100dvh] w-full justify-center'>
    <div className='flex w-full max-w-md flex-col gap-y-4 px-6 py-4'>
      <div className='flex h-10 items-center'>
        <Button
          type='button'
          aria-label='Back'
          icon={<IoChevronBack className='h-5 w-5' />}
          className='rounded-full p-2'
          variant={ButtonVariant.SECONDARY}
          onClick={onBack}
        />
      </div>
      <p className='text-sm text-slate-500'>Step {step} of 2</p>
      <h1 className='text-app-default text-2xl font-semibold'>{title}</h1>
      {children}
    </div>
  </div>
)

export default RecoverLayout
