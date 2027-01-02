import { PropsWithChildren, useId } from 'react'
import { FaChevronDown } from 'react-icons/fa6'
import { useFormItem } from '@/components/commons/FormItem/context'

type SelectButtonProps = {
  isOpen: boolean
  onClick: () => void
} & PropsWithChildren

const SelectButton = ({ isOpen, onClick, children }: SelectButtonProps) => {
  const buttonId = useId()
  const field = useFormItem()
  if (!field) throw new Error('SelectButton must be inside a FormItem')

  return (
    <button
      id={buttonId}
      type='button'
      aria-haspopup='dialog'
      aria-expanded={isOpen}
      aria-labelledby={`${field.labelId} ${buttonId}`}
      aria-describedby={field.describedBy}
      className='text-app-default focus-visible-app bg-app-background grid w-full grid-cols-[1fr_auto] items-center gap-x-2 rounded-md p-2.5 text-left text-base hover:cursor-pointer'
      onClick={onClick}
    >
      <div className='truncate'>{children}</div>
      <FaChevronDown className='h-4 w-4 text-slate-500' />
    </button>
  )
}

export default SelectButton
