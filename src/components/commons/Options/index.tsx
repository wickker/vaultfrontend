import { Fragment, JSX, KeyboardEvent, useId } from 'react'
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
  const list = e.currentTarget.closest('[data-options]')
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

const Options = <T,>({ options, value, label, onSelect }: OptionsProps<T>) => {
  const id = useId()
  const optionId = (o: OptionItem<T>) => `${id}-${String(o.value)}`
  // A listbox may hold only options, so a row that brings other controls sits
  // after it, and the listbox owns the row's option by id.
  const inList = options.filter((o) => !o.wrap)
  const wrapped = options.filter((o) => o.wrap)

  const renderOption = (o: OptionItem<T>): JSX.Element => {
    const isSelected = o.value === value
    if (o.disabled)
      return <p className='text-app-default truncate py-3'>{o.text}</p>

    return (
      <button
        type='button'
        role='option'
        id={optionId(o)}
        aria-selected={isSelected}
        className={mc(
          'grid w-full grid-cols-[1fr_auto] items-center gap-x-2 py-3',
          o.wrap && 'focus-visible:-outline-offset-2'
        )}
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
    )
  }

  const renderRow = (o: OptionItem<T>) => (
    <Fragment key={String(o.value)}>
      {o.heading && (
        <p className='pt-5 pb-1 text-sm text-slate-500'>{o.heading}</p>
      )}
      {o.wrap ? o.wrap(renderOption(o)) : renderOption(o)}
      <div className='h-[1px] w-full bg-slate-200' aria-hidden='true' />
    </Fragment>
  )

  return (
    <div data-options>
      <div
        role='listbox'
        aria-label={label}
        aria-owns={
          wrapped
            .filter((o) => !o.disabled)
            .map(optionId)
            .join(' ') || undefined
        }
      >
        {inList.map(renderRow)}
      </div>
      {wrapped.map(renderRow)}
    </div>
  )
}

export default Options
