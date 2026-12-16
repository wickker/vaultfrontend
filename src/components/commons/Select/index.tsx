import { useId, useState } from 'react'
import { FaChevronDown } from 'react-icons/fa6'
import { useFormItem } from '../FormItem/context'
import { OptionItem } from '@/@types/commons'
import { Options, Menu } from '@/components/commons'

type SelectProps<T = string> = {
  options: Array<OptionItem<T>>
  value: T
  onChange: (v: T) => void
}

// Names itself from the FormItem around it, so it must sit inside one.
const Select = <T,>({ options = [], value, onChange }: SelectProps<T>) => {
  const [isVisible, setIsVisible] = useState(false)
  const buttonId = useId()
  const field = useFormItem()
  if (!field) throw new Error('Select must be inside a FormItem')

  const getLabel = () => {
    const selectedOption = options.find((o) => o.value === value)
    if (!selectedOption)
      return <span className='text-slate-500'>Select an option</span>
    return selectedOption.text
  }

  const handleSelect = (v: T) => {
    onChange(v)
    setIsVisible(false)
  }

  return (
    <>
      <Menu
        isVisible={isVisible}
        label={field.label}
        onClose={() => setIsVisible(false)}
      >
        <Options
          options={options}
          value={value}
          label={field.label}
          onSelect={handleSelect}
        />
      </Menu>

      <button
        id={buttonId}
        type='button'
        aria-haspopup='dialog'
        aria-expanded={isVisible}
        aria-labelledby={`${field.labelId} ${buttonId}`}
        aria-describedby={field.describedBy}
        className='text-app-default focus-visible-app bg-app-background grid w-full grid-cols-[1fr_auto] items-center gap-x-2 rounded-md p-2.5 text-left text-base hover:cursor-pointer'
        onClick={() => setIsVisible(true)}
      >
        <div className='truncate'>{getLabel()}</div>
        <FaChevronDown className='h-4 w-4 text-slate-500' />
      </button>
    </>
  )
}

export default Select
