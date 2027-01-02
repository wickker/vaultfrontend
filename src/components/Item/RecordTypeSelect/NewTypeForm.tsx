import { Ref, useRef } from 'react'
import TypeForm, { ExistingType } from './TypeForm'
import { RecordTypeRef } from '@/@types/recordTypes'
import { useCreateRecordType } from '@/hooks/queries/useRecordType'
import { BindError } from '@/utils/functions/rows'

type NewTypeFormProps = {
  nameRef: Ref<HTMLInputElement>
  existingTypes: ReadonlyArray<ExistingType>
  onPick: (type: RecordTypeRef) => void
  onPartlySaved: () => void
  onCancel: () => void
}

const NewTypeForm = ({
  nameRef,
  existingTypes,
  onPick,
  onPartlySaved,
  onCancel,
}: NewTypeFormProps) => {
  const isAddingRef = useRef(false)
  const createRecordType = useCreateRecordType()

  return (
    <TypeForm
      nameRef={nameRef}
      existingTypes={existingTypes}
      submitLabel={(taken) => (taken ? `Use ${taken.name}` : 'Add type')}
      isSaving={createRecordType.isPending}
      onCancel={onCancel}
      onSubmit={(check, isHidden) => {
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
      }}
    />
  )
}

export default NewTypeForm
