import { ComponentProps, forwardRef } from 'react'
import { useFormItem } from '../FormItem/context'
import { mc } from '@/utils/functions/commons'

const Input = forwardRef<HTMLInputElement, ComponentProps<'input'>>(
  ({ className, ...props }, ref) => {
    const field = useFormItem()

    return (
      <input
        className={mc(
          'text-app-default focus-visible-app block w-full rounded-md bg-white p-2.5 text-base',
          className
        )}
        ref={ref}
        id={field?.id}
        aria-describedby={field?.describedBy}
        aria-invalid={field?.invalid || undefined}
        {...props}
      />
    )
  }
)

export default Input
