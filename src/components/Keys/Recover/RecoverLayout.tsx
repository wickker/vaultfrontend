import { PropsWithChildren } from 'react'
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
      <div className='flex justify-start'>
        <Button
          type='button'
          variant={ButtonVariant.LINK}
          className='-ml-4'
          onClick={onBack}
        >
          Back
        </Button>
      </div>
      <p className='text-sm text-slate-500'>Step {step} of 2</p>
      <h1 className='text-app-default text-2xl font-semibold'>{title}</h1>
      {children}
    </div>
  </div>
)

export default RecoverLayout
