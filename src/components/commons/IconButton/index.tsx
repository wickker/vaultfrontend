import { ComponentProps, forwardRef } from 'react'
import { mc } from '@/utils/functions/commons'

type IconButtonProps = {
  label: string
} & Omit<ComponentProps<'button'>, 'aria-label'>

const IconButton = forwardRef<HTMLButtonElement, IconButtonProps>(
  ({ label, className, type = 'button', children, ...props }, ref) => (
    <button
      className={mc('hover:cursor-pointer', className)}
      ref={ref}
      type={type}
      aria-label={label}
      {...props}
    >
      {children}
    </button>
  )
)

export default IconButton
