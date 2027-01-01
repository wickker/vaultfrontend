import { Fragment, KeyboardEvent } from 'react'
import { FaCheck } from 'react-icons/fa'
import { OptionItem } from '@/@types/commons'
import { mc } from '@/utils/functions/commons'

type OptionsProps<T = string> = {
  options: Array<OptionItem<T>>
  value: T
  label: string
  onSelect: (v: T) => void
}

const handleKeyDown = (e: KeyboardEvent<HTMLButtonElement>) => {
  const list = e.currentTarget.parentElement
  if (!list) return
  const items = Array.from(list.querySelectorAll<HTMLElement>('[role=option]'))
  const at = items.indexOf(e.currentTarget)
  const target = {
    ArrowDown: items[Math.min(at + 1, items.length - 1)],
    ArrowUp: items[Math.max(at - 1, 0)],
    Home: items[0],
    End: items[items.length - 1],
  }[e.key]
  if (!target) return
  e.preventDefault()
  target.focus()
}

const Options = <T,>({ options, value, label, onSelect }: OptionsProps<T>) => (
  <div role='listbox' aria-label={label}>
    {options.map((o) => {
      const isSelected = o.value === value

      return (
        <Fragment key={String(o.value)}>
          {o.heading && (
            <p className='pt-5 pb-1 text-sm text-slate-500'>{o.heading}</p>
          )}
          {o.disabled ? (
            <p className='text-app-default truncate py-3'>{o.text}</p>
          ) : (
            <button
              type='button'
              role='option'
              aria-selected={isSelected}
              className='grid w-full grid-cols-[1fr_auto] items-center gap-x-2 py-3'
              onClick={() => onSelect(o.value)}
              onKeyDown={handleKeyDown}
            >
              <div
                className={mc(
                  'text-app-default truncate text-left',
                  isSelected && 'font-semibold'
                )}
              >
                {o.text}
              </div>
              {isSelected && (
                <FaCheck className='h-5 w-5 font-normal text-[#50d764]' />
              )}
            </button>
          )}
          <div className='h-[1px] w-full bg-slate-200' aria-hidden='true' />
        </Fragment>
      )
    })}
  </div>
)

export default Options
