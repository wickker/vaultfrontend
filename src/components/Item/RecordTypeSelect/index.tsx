import { useEffect, useEffectEvent, useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { BsTrash } from 'react-icons/bs'
import { FaPlus } from 'react-icons/fa6'
import { RiLoader4Line } from 'react-icons/ri'
import EditTypeForm from './EditTypeForm'
import NewTypeForm from './NewTypeForm'
import YourTypeRow from './YourTypeRow'
import { OptionItem } from '@/@types/commons'
import {
  ListedRecordType,
  OwnRecordType,
  RecordType,
  RecordTypeRef,
} from '@/@types/recordTypes'
import {
  Button,
  IconButton,
  Menu,
  ModalConfirmDelete,
  Options,
  SelectButton,
} from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import {
  useDeleteRecordType,
  useIsCreatingRecordType,
  useRecordTypesQuery,
} from '@/hooks/queries/useRecordType'
import { BuiltInRecordType } from '@/utils/constants/enums'
import { recordTypeLabel } from '@/utils/functions/recordTypes'

type RecordTypeSelectProps = {
  value: RecordTypeRef
  // The type the record already has. It may be deleted, and so not listed.
  ownType?: OwnRecordType
  // What the field goes back to if the type you picked is deleted.
  fallback: RecordTypeRef
  onChange: (type: RecordTypeRef) => void
  onAdded: () => void
}

const BUILT_IN_TYPES = Object.values(BuiltInRecordType).map((name) => ({
  kind: 'builtin' as const,
  name,
}))

type View =
  | { kind: 'list' }
  | { kind: 'new' }
  | { kind: 'edit'; type: ListedRecordType }
  | null

type Deletion = {
  type: ListedRecordType
  slideBack?: () => void
  isOpen: boolean
}

const typeKey = (type: RecordTypeRef) =>
  type.kind === 'builtin' ? type.name : String(type.id)

const toOption = (type: RecordType): OptionItem => ({
  text: recordTypeLabel(type),
  value: typeKey(type),
})

const editButtonId = (id: number) => `edit-record-type-${id}`

const deleteMessage = (type: ListedRecordType) => {
  const question = 'Do you really want to delete this type?'
  if (type.recordCount === 0) return `${question} No records use it.`
  const uses = type.recordCount === 1 ? 'record uses' : 'records use'
  return `${question} ${type.recordCount} ${uses} it and will still show “${recordTypeLabel(type)}”. You won't be able to pick it again.`
}

const RecordTypeSelect = ({
  value,
  ownType: openedWith,
  fallback,
  onChange,
  onAdded,
}: RecordTypeSelectProps) => {
  const [view, setView] = useState<View>(null)
  const [deletion, setDeletion] = useState<Deletion>()
  const nameRef = useRef<HTMLInputElement>(null)
  const newTypeRef = useRef<HTMLButtonElement>(null)
  const deletingIdRef = useRef<number>(undefined)
  const recordTypes = useRecordTypesQuery()
  const deleteRecordType = useDeleteRecordType()
  const isCreating = useIsCreatingRecordType()
  const loaded = recordTypes.data

  // The record's type as the form opened, then as last listed, so a type you
  // rename and then delete keeps the new name.
  const [ownType, setOwnType] = useState(openedWith)
  const listedOwnType = loaded?.find((t) => t.id === openedWith?.id)
  if (listedOwnType && listedOwnType !== ownType) setOwnType(listedOwnType)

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

  // A record can keep the deleted type it has, but not take a deleted one.
  const isPickDeleted =
    value.kind === 'custom' &&
    value.id !== ownType?.id &&
    !!loaded &&
    !loaded.some((t) => t.id === value.id)
  const dropDeletedPick = useEffectEvent(() => onChange(fallback))
  useEffect(() => {
    if (isPickDeleted) dropDeletedPick()
  }, [isPickDeleted])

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
    flushSync(() => setView({ kind: 'new' }))
    nameRef.current?.focus()
  }

  // Focus goes to the first of these that can take it.
  const focusInList = (editedId?: number) => {
    const edit =
      editedId === undefined
        ? null
        : document.getElementById(editButtonId(editedId))
    const newType = newTypeRef.current
    if (edit) edit.focus()
    else if (newType && !newType.disabled) newType.focus()
    else newType?.closest<HTMLElement>('[role=dialog]')?.focus()
  }

  const handleBackToList = (editedId?: number) => {
    flushSync(() => setView({ kind: 'list' }))
    focusInList(editedId)
  }

  // Leaving a form, however you do it, goes back to the list it opened from.
  const handleClose = () => {
    if (view?.kind === 'edit') handleBackToList(view.type.id)
    else if (view?.kind === 'new') handleBackToList()
    else setView(null)
  }

  const handleEdit = (type: ListedRecordType) => {
    flushSync(() => setView({ kind: 'edit', type }))
    nameRef.current?.focus()
  }

  const askToDelete = (type: ListedRecordType, slideBack?: () => void) =>
    setDeletion({ type, slideBack, isOpen: true })

  const closeDeletion = () => setDeletion((d) => d && { ...d, isOpen: false })

  const handleCancelDelete = () => {
    closeDeletion()
    deletion?.slideBack?.()
  }

  const handleDelete = (id: number) => {
    // The state behind the spinner is too late to stop a second tap.
    if (deletingIdRef.current === id) return
    deletingIdRef.current = id
    deleteRecordType.mutate(id, {
      // You may have moved on while it ran, so this touches only what still
      // shows the deleted type.
      onSuccess: () => {
        setDeletion((d) => (d?.type.id === id ? { ...d, isOpen: false } : d))
        let wasEditing = false
        flushSync(() =>
          setView((v) => {
            wasEditing = v?.kind === 'edit' && v.type.id === id
            return wasEditing ? { kind: 'list' } : v
          })
        )
        if (wasEditing) focusInList()
      },
      onError: () => {
        deletingIdRef.current = undefined
      },
    })
  }

  const options: Array<OptionItem> = [
    ...BUILT_IN_TYPES.map(toOption),
    ...yourTypes.map((t, i): OptionItem => {
      const listed = loaded?.find((l) => l.id === t.id)
      return {
        ...toOption(t),
        heading: i === 0 ? 'Your types' : undefined,
        // A name you can't read is no choice to offer, unless it's in use.
        disabled: t.unreadable && t.id !== ownType?.id,
        // A deleted type can't be renamed or deleted again.
        wrap: (option) =>
          listed ? (
            <YourTypeRow
              option={option}
              type={listed}
              editId={editButtonId(listed.id)}
              onEdit={handleEdit}
              onSwipe={askToDelete}
              onSwipeBack={closeDeletion}
            />
          ) : (
            option
          ),
      }
    }),
  ]

  const existingTypes = [
    ...BUILT_IN_TYPES.map((t) => ({ name: t.name, ref: t })),
    ...(loaded ?? []).flatMap((t) =>
      t.unreadable ? [] : [{ name: t.name, ref: t }]
    ),
  ]
  const title = {
    list: undefined,
    new: 'New Type',
    edit: 'Update Type',
  }[view?.kind ?? 'list']
  const isList = view?.kind !== 'new' && view?.kind !== 'edit'

  const renderView = () => {
    if (view?.kind === 'new')
      return (
        <NewTypeForm
          nameRef={nameRef}
          existingTypes={existingTypes}
          onPick={handleAdded}
          onPartlySaved={() => handleBackToList()}
          onCancel={handleClose}
        />
      )
    if (view?.kind === 'edit')
      return (
        <EditTypeForm
          // A form for one type must not carry its fields to another.
          key={view.type.id}
          nameRef={nameRef}
          type={view.type}
          existingTypes={existingTypes}
          onSaved={() => handleBackToList(view.type.id)}
          onCancel={handleClose}
        />
      )
    return (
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
    )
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
        label={title ?? 'Type'}
        title={title}
        action={
          view?.kind === 'edit' ? (
            <IconButton
              label={`Delete ${recordTypeLabel(view.type)}`}
              onClick={() => askToDelete(view.type)}
            >
              <BsTrash className='text-app-danger h-7 w-7' />
            </IconButton>
          ) : undefined
        }
        onClose={handleClose}
        className={isList ? 'max-h-[calc(100%-64px)]' : undefined}
        bodyClassName={
          isList
            ? 'scrollbar min-h-0 overflow-y-auto overscroll-contain pb-0'
            : 'p-0'
        }
        footer={
          isList ? (
            <div className='px-6 pt-3 pb-6'>
              <Button
                ref={newTypeRef}
                variant={ButtonVariant.OUTLINE}
                className='w-full'
                icon={<FaPlus className='h-5 w-5' />}
                // A name can't be checked against types that aren't here yet,
                // or against one that is still being added.
                disabled={!loaded || isCreating}
                onClick={handleNewType}
              >
                New type
              </Button>
            </div>
          ) : undefined
        }
      >
        {renderView()}
      </Menu>

      <ModalConfirmDelete
        isVisible={!!deletion?.isOpen}
        onConfirm={() => deletion && handleDelete(deletion.type.id)}
        onClose={handleCancelDelete}
        text={
          deletion
            ? deleteMessage(
                // The count may have been reloaded since you asked.
                loaded?.find((t) => t.id === deletion.type.id) ?? deletion.type
              )
            : ''
        }
        isLoading={
          deleteRecordType.isPending &&
          deleteRecordType.variables === deletion?.type.id
        }
      />

      <SelectButton
        isOpen={view !== null}
        onClick={() => setView({ kind: 'list' })}
      >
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
