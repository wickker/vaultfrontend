import { useState } from 'react'
import SelectButton from './SelectButton'
import { OptionItem } from '@/@types/commons'
import { Options, Menu } from '@/components/commons'
import { useFormItem } from '@/components/commons/FormItem/context'

type SelectProps<T = string> = {
  options: Array<OptionItem<T>>
  value: T
  onChange: (v: T) => void
}

const Select = <T,>({ options = [], value, onChange }: SelectProps<T>) => {
  const [isVisible, setIsVisible] = useState(false)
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

      <SelectButton isOpen={isVisible} onClick={() => setIsVisible(true)}>
        {getLabel()}
      </SelectButton>
    </>
  )
}

export default Select
