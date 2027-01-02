import { Ref, useRef } from 'react'
import TypeForm, { ExistingType } from './TypeForm'
import { OwnRecordType } from '@/@types/recordTypes'
import { useUpdateRecordType } from '@/hooks/queries/useRecordType'

type EditTypeFormProps = {
  nameRef: Ref<HTMLInputElement>
  type: OwnRecordType
  existingTypes: ReadonlyArray<ExistingType>
  onSaved: () => void
  onCancel: () => void
}

const EditTypeForm = ({
  nameRef,
  type,
  existingTypes,
  onSaved,
  onCancel,
}: EditTypeFormProps) => {
  const isSavingRef = useRef(false)
  const updateRecordType = useUpdateRecordType()

  return (
    <TypeForm
      nameRef={nameRef}
      initialName={type.unreadable ? '' : type.name}
      initialIsHidden={type.isHidden}
      existingTypes={existingTypes}
      editedId={type.id}
      submitLabel={() => 'Save'}
      isSaving={updateRecordType.isPending}
      onCancel={onCancel}
      onSubmit={(check, isHidden) => {
        if (check.kind !== 'valid' || isSavingRef.current) return
        isSavingRef.current = true
        updateRecordType.mutate(
          { id: type.id, name: check.name, isHidden },
          {
            onSuccess: onSaved,
            onError: () => {
              isSavingRef.current = false
            },
          }
        )
      }}
    />
  )
}

export default EditTypeForm
