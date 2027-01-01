import { FormEvent, MouseEvent, Ref, useId, useState } from 'react'
import { RecordTypeRef } from '@/@types/recordTypes'
import { Button, FormItem, Input, Switch } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import { checkTypeName } from '@/utils/functions/recordTypeName'

export type ExistingType = { name: string; ref: RecordTypeRef }

type TypeFormProps = {
  nameRef: Ref<HTMLInputElement>
  initialName?: string
  initialIsHidden?: boolean
  existingTypes: ReadonlyArray<ExistingType>
  // The type being renamed.
  editedId?: number
  submitLabel: (taken?: ExistingType) => string
  isSaving: boolean
  onSubmit: (check: TypeNameCheck, isHidden: boolean) => void
  onCancel: () => void
}

type TypeNameCheck = ReturnType<typeof checkTypeName<ExistingType>>

const keepFocus = (e: MouseEvent) => e.preventDefault()

const TypeForm = ({
  nameRef,
  initialName = '',
  initialIsHidden = true,
  existingTypes,
  editedId,
  submitLabel,
  isSaving,
  onSubmit,
  onCancel,
}: TypeFormProps) => {
  const [name, setName] = useState(initialName)
  const [isHidden, setIsHidden] = useState(initialIsHidden)
  // No message until you leave the field or tap the button.
  const [isTouched, setIsTouched] = useState(false)
  const formId = useId()
  const check = checkTypeName(
    name,
    existingTypes,
    (t) => t.ref.kind === 'custom' && t.ref.id === editedId
  )

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    // React bubbles this through the sheet's portal into the record form.
    e.stopPropagation()
    setIsTouched(true)
    onSubmit(check, isHidden)
  }

  return (
    <>
      <form id={formId} className='px-6 pt-6 pb-3' onSubmit={handleSubmit}>
        <FormItem
          label='Name'
          error={isTouched && check.kind !== 'valid' ? check.message : ''}
          status={
            check.kind === 'valid' && check.name !== name
              ? `Saves as “${check.name}”.`
              : ''
          }
          truncateMessage
        >
          <Input
            ref={nameRef}
            className='bg-app-background'
            autoCapitalize='none'
            autoCorrect='off'
            autoComplete='off'
            value={name}
            onChange={(e) => setName(e.target.value)}
            onBlur={() => setIsTouched(true)}
          />
        </FormItem>

        <div className='mt-3 flex h-[50px] items-center justify-between'>
          <p className='text-app-default font-semibold'>Hide value</p>
          <Switch
            checked={isHidden}
            label='Hide value'
            onChange={() => setIsHidden((prev) => !prev)}
          />
        </div>
      </form>

      <div className='flex items-center justify-between gap-x-4 px-6 pt-3 pb-6'>
        <Button variant={ButtonVariant.SECONDARY} onClick={onCancel}>
          Cancel
        </Button>
        <Button
          type='submit'
          form={formId}
          className='min-w-0'
          isLoading={isSaving}
          // Taking focus from Name would close a phone's keyboard before
          // Value can get the cursor.
          onMouseDown={keepFocus}
        >
          <span className='truncate'>
            {submitLabel(check.kind === 'taken' ? check.taken : undefined)}
          </span>
        </Button>
      </div>
    </>
  )
}

export default TypeForm
