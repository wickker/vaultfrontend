import { PropsWithChildren, useState } from 'react'
import { OptionItem } from '@/@types/commons'
import { Chip, Options, Menu } from '@/components/commons'

type FilterChipProps<T = string> = {
  // What the chip filters or sorts by, such as "Category". It names the menu.
  label: string
  isDisabled?: boolean
  isPrimary?: boolean
  options: Array<OptionItem<T>>
  value: T
  onChange: (v: T) => void
} & PropsWithChildren

const FilterChip = <T,>({
  label,
  isDisabled = false,
  isPrimary = false,
  options = [],
  value,
  onChange,
  children,
}: FilterChipProps<T>) => {
  const [isVisible, setIsVisible] = useState(false)

  const handleSelect = (v: T) => {
    onChange(v)
    setIsVisible(false)
  }

  return (
    <>
      <Chip
        disabled={isDisabled}
        isPrimary={isPrimary}
        aria-haspopup='dialog'
        aria-expanded={isVisible}
        onClick={() => setIsVisible(true)}
      >
        {children}
      </Chip>

      <Menu
        isVisible={isVisible}
        label={label}
        onClose={() => setIsVisible(false)}
      >
        <Options
          options={options}
          value={value}
          label={label}
          onSelect={handleSelect}
        />
      </Menu>
    </>
  )
}

export default FilterChip
