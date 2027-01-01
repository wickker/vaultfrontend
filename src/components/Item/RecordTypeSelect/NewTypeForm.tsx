import { FormEvent, MouseEvent, Ref, useId, useRef, useState } from 'react'
import { RecordTypeRef } from '@/@types/recordTypes'
import { Button, FormItem, Input, Switch } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import { useCreateRecordType } from '@/hooks/queries/useRecordType'
import { checkTypeName } from '@/utils/functions/recordTypeName'
import { BindError } from '@/utils/functions/rows'

type NewTypeFormProps = {
  nameRef: Ref<HTMLInputElement>
  existingTypes: ReadonlyArray<{ name: string; ref: RecordTypeRef }>
  onPick: (type: RecordTypeRef) => void
  onPartlySaved: () => void
  onCancel: () => void
}

const keepFocus = (e: MouseEvent) => e.preventDefault()

const NewTypeForm = ({
  nameRef,
  existingTypes,
  onPick,
  onPartlySaved,
  onCancel,
}: NewTypeFormProps) => {
  const [name, setName] = useState('')
  const [isHidden, setIsHidden] = useState(true)
  // No message until you leave the field or tap the button.
  const [isTouched, setIsTouched] = useState(false)
  const isAddingRef = useRef(false)
  const createRecordType = useCreateRecordType()
  const formId = useId()
  const check = checkTypeName(name, existingTypes)

  const handleSubmit = (e: FormEvent) => {
    e.preventDefault()
    // React bubbles this through the sheet's portal into the record form.
    e.stopPropagation()
    setIsTouched(true)
    if (check.kind === 'taken') return onPick(check.taken.ref)
    // The state behind the spinner is too late to stop a second tap.
    if (check.kind !== 'valid' || isAddingRef.current) return
    isAddingRef.current = true
    createRecordType.mutate(
      { name: check.name, isHidden },
      {
        onSuccess: (type) => onPick({ kind: 'custom', id: type.id }),
        // After a success the form stays tappable while the sheet fades out.
        onError: (err) => {
          isAddingRef.current = false
          if (err instanceof BindError) onPartlySaved()
        },
      }
    )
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
          isLoading={createRecordType.isPending}
          // Taking focus from Name would close a phone's keyboard before
          // Value can get the cursor.
          onMouseDown={keepFocus}
        >
          <span className='truncate'>
            {check.kind === 'taken' ? `Use ${check.taken.name}` : 'Add type'}
          </span>
        </Button>
      </div>
    </>
  )
}

export default NewTypeForm
