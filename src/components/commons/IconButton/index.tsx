import { ComponentProps } from 'react'
import { mc } from '@/utils/functions/commons'

type IconButtonProps = {
  label: string
} & Omit<ComponentProps<'button'>, 'aria-label'>

const IconButton = ({
  label,
  className,
  type = 'button',
  children,
  ...props
}: IconButtonProps) => (
  <button
    className={mc('hover:cursor-pointer', className)}
    type={type}
    aria-label={label}
    {...props}
  >
    {children}
  </button>
)

export default IconButton
