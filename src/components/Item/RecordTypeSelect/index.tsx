import { useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { FaPlus } from 'react-icons/fa6'
import { RiLoader4Line } from 'react-icons/ri'
import NewTypeForm from './NewTypeForm'
import { OptionItem } from '@/@types/commons'
import { OwnRecordType, RecordType, RecordTypeRef } from '@/@types/recordTypes'
import { Button, Menu, Options, SelectButton } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import { useRecordTypesQuery } from '@/hooks/queries/useRecordType'
import { BuiltInRecordType } from '@/utils/constants/enums'
import { recordTypeLabel } from '@/utils/functions/recordTypes'

type RecordTypeSelectProps = {
  value: RecordTypeRef
  // The type the record already has. It may be deleted, and so not listed.
  ownType?: OwnRecordType
  onChange: (type: RecordTypeRef) => void
  onAdded: () => void
}

const BUILT_IN_TYPES = Object.values(BuiltInRecordType).map((name) => ({
  kind: 'builtin' as const,
  name,
}))

const typeKey = (type: RecordTypeRef) =>
  type.kind === 'builtin' ? type.name : String(type.id)

const toOption = (type: RecordType): OptionItem => ({
  text: recordTypeLabel(type),
  value: typeKey(type),
})

const RecordTypeSelect = ({
  value,
  ownType,
  onChange,
  onAdded,
}: RecordTypeSelectProps) => {
  const [view, setView] = useState<'list' | 'new' | null>(null)
  const nameRef = useRef<HTMLInputElement>(null)
  const newTypeRef = useRef<HTMLButtonElement>(null)
  const recordTypes = useRecordTypesQuery()
  const loaded = recordTypes.data

  // A deleted type leaves the list. Its record can still come back to it after
  // you pick another.
  const isOwnShown =
    !!ownType &&
    !loaded?.some((t) => t.id === ownType.id) &&
    (!loaded || typeKey(value) !== typeKey(ownType))
  const yourTypes = [...(loaded ?? []), ...(isOwnShown ? [ownType] : [])]
  const types = [...BUILT_IN_TYPES, ...yourTypes]
  const selected = [...types, ...(ownType ? [ownType] : [])].find(
    (t) => typeKey(t) === typeKey(value)
  )

  const options = [
    ...BUILT_IN_TYPES.map(toOption),
    ...yourTypes.map((t, i) => ({
      ...toOption(t),
      heading: i === 0 ? 'Your types' : undefined,
      // A name you can't read is no choice to offer, unless it's in use.
      disabled: t.unreadable && t.id !== ownType?.id,
    })),
  ]

  const handlePick = (type: RecordTypeRef) => {
    onChange(type)
    setView(null)
  }

  // Value takes the cursor before the sheet goes, so a phone keeps its
  // keyboard up.
  const handleAdded = (type: RecordTypeRef) => {
    onChange(type)
    onAdded()
    setView(null)
  }

  // Focus inside the tap, or a phone doesn't open its keyboard.
  const handleNewType = () => {
    flushSync(() => setView('new'))
    nameRef.current?.focus()
  }

  const handleBackToList = () => {
    flushSync(() => setView('list'))
    newTypeRef.current?.focus()
  }

  const renderLoadState = () => {
    if (loaded) return null
    return (
      <>
        {yourTypes.length === 0 && (
          <p className='pt-5 pb-1 text-sm text-slate-500'>Your types</p>
        )}
        {recordTypes.isError ? (
          <div className='grid grid-cols-[1fr_auto] items-center gap-x-4 py-1'>
            <p className='text-app-default'>Couldn&apos;t load your types.</p>
            <Button
              variant={ButtonVariant.OUTLINE}
              onClick={() => void recordTypes.refetch()}
            >
              Retry
            </Button>
          </div>
        ) : (
          <div
            className='flex items-center justify-center py-3 text-slate-400'
            role='status'
            aria-label='Loading your types'
          >
            <RiLoader4Line className='h-6 w-6 animate-spin' />
          </div>
        )}
      </>
    )
  }

  return (
    <>
      <Menu
        isVisible={view !== null}
        label={view === 'new' ? 'New Type' : 'Type'}
        title={view === 'new' ? 'New Type' : undefined}
        onClose={() => setView(null)}
        className={view === 'new' ? undefined : 'max-h-[calc(100%-64px)]'}
        bodyClassName={
          view === 'new'
            ? 'p-0'
            : 'scrollbar min-h-0 overflow-y-auto overscroll-contain pb-0'
        }
        footer={
          view === 'new' ? undefined : (
            <div className='px-6 pt-3 pb-6'>
              <Button
                ref={newTypeRef}
                variant={ButtonVariant.OUTLINE}
                className='w-full'
                icon={<FaPlus className='h-5 w-5' />}
                // A name can't be checked against types that aren't here yet.
                disabled={!loaded}
                onClick={handleNewType}
              >
                New type
              </Button>
            </div>
          )
        }
      >
        {view === 'new' ? (
          <NewTypeForm
            nameRef={nameRef}
            existingTypes={[
              ...BUILT_IN_TYPES.map((t) => ({ name: t.name, ref: t })),
              ...(loaded ?? []).flatMap((t) =>
                t.unreadable ? [] : [{ name: t.name, ref: t }]
              ),
            ]}
            onPick={handleAdded}
            onPartlySaved={handleBackToList}
            onCancel={handleBackToList}
          />
        ) : (
          <>
            <Options
              options={options}
              value={typeKey(value)}
              label='Type'
              onSelect={(key) => {
                const type = types.find((t) => typeKey(t) === key)
                if (type) handlePick(type)
              }}
            />
            {renderLoadState()}
          </>
        )}
      </Menu>

      <SelectButton isOpen={view !== null} onClick={() => setView('list')}>
        {selected ? (
          recordTypeLabel(selected)
        ) : (
          <span className='text-slate-500'>Select an option</span>
        )}
      </SelectButton>
    </>
  )
}

export default RecordTypeSelect
