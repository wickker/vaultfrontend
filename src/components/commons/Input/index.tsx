import { ComponentProps } from 'react'
import { useFormItem } from '@/components/commons/FormItem/context'
import { mc } from '@/utils/functions/commons'

const Input = ({ className, ...props }: ComponentProps<'input'>) => {
  const field = useFormItem()

  return (
    <input
      className={mc(
        'text-app-default focus-visible-app block w-full rounded-md bg-white p-2.5 text-base',
        className
      )}
      id={field?.id}
      aria-describedby={field?.describedBy}
      aria-invalid={field?.invalid || undefined}
      {...props}
    />
  )
}

export default Input
