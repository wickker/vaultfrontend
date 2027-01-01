import { BaseSyntheticEvent, useId, useState } from 'react'
import { zodResolver } from '@hookform/resolvers/zod'
import { useForm, useWatch, Controller } from 'react-hook-form'
import { BsTrash } from 'react-icons/bs'
import { RxCross2 } from 'react-icons/rx'
import { Navigate, useNavigate, useParams } from 'react-router'
import { RecordModalStateSchema } from '@/@types/commons'
import { Record, RecordFormSchema } from '@/@types/records'
import { RecordTypeRef } from '@/@types/recordTypes'
import {
  FormItem,
  IconButton,
  Input,
  Modal,
  ModalConfirmDelete,
  Select,
  ModalFooter,
} from '@/components/commons'
import GeneratePassword from '@/components/Item/GeneratePassword'
import {
  useCreateRecord,
  useDeleteRecord,
  useUpdateRecord,
} from '@/hooks/queries/useRecord'
import { useModalTarget } from '@/hooks/useModal'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { BuiltInRecordType } from '@/utils/constants/enums'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import { parseItemId } from '@/utils/functions/items'
import { recordTypeLabel } from '@/utils/functions/recordTypes'

type RecordTarget = { kind: 'create' } | { kind: 'edit'; record: Record }

const BUILT_IN_TYPES = Object.values(BuiltInRecordType).map((name) => ({
  kind: 'builtin' as const,
  name,
}))

const typeKey = (type: RecordTypeRef) =>
  type.kind === 'builtin' ? type.name : String(type.id)

const RecordModal = () => {
  const itemId = parseItemId(useParams().id)
  const { previousLocation, target } = useModalTarget(
    RecordModalStateSchema,
    (modal, queryClient): RecordTarget | undefined => {
      if (itemId === undefined) return undefined
      if (modal.kind === 'create') return modal
      const record = queryClient
        .getQueryData(QUERY_KEYS.GET_RECORDS(itemId))
        ?.records.find((r) => r.id === modal.id)
      return record && { kind: 'edit', record }
    }
  )

  if (!target || itemId === undefined)
    return <Navigate to={previousLocation} replace />

  return <RecordForm itemId={itemId} target={target} />
}

const RecordForm = ({
  itemId,
  target,
}: {
  itemId: number
  target: RecordTarget
}) => {
  'use no memo' // react-hook-form needs register() to run on every render

  const [isDeleteConfirmationVisible, setIsDeleteConfirmationVisible] =
    useState(false)

  const navigate = useNavigate()
  const readableRecord =
    target.kind === 'edit' && !target.record.unreadable
      ? target.record
      : undefined
  // The list holds your type only while you edit a record that has it.
  const typeOptions =
    readableRecord?.type.kind === 'custom'
      ? [...BUILT_IN_TYPES, readableRecord.type]
      : BUILT_IN_TYPES
  const defaultValues: { type: RecordTypeRef; value: string } = readableRecord
    ? { type: readableRecord.type, value: readableRecord.value }
    : {
        type: { kind: 'builtin', name: BuiltInRecordType.PASSWORD },
        value: '',
      }
  const {
    control,
    register,
    handleSubmit,
    formState: { errors },
    reset,
    setValue,
  } = useForm({
    resolver: zodResolver(RecordFormSchema),
    values: defaultValues,
  })
  const type = useWatch({ control, name: 'type' })
  const titleId = useId()
  const title = target.kind === 'edit' ? 'Update Record' : 'Add Record'

  const createRecord = useCreateRecord(handleCancel, handleCancel)
  const updateRecord = useUpdateRecord(itemId, handleCancel)
  const deleteRecord = useDeleteRecord(itemId, () => {
    setIsDeleteConfirmationVisible(false)
    handleCancel()
  })

  const handleSave = (e?: BaseSyntheticEvent) => {
    void handleSubmit((d) => {
      if (target.kind === 'create') {
        createRecord.mutate({ type: d.type, value: d.value, item_id: itemId })
        return
      }
      updateRecord.mutate({
        id: target.record.id,
        type: d.type,
        value: d.value,
      })
    })(e)
  }

  function handleCancel() {
    reset(defaultValues)
    void navigate(-1)
  }

  const handleAutofill = (v: string) => setValue('value', v)

  return (
    <>
      <Modal
        isVisible
        titleId={titleId}
        onClose={handleCancel}
        footer={
          <ModalFooter
            onCancel={handleCancel}
            onSave={handleSave}
            isSaveLoading={createRecord.isPending || updateRecord.isPending}
          />
        }
        header={
          <div className='text-app-default flex items-center justify-between p-6'>
            <h1 id={titleId} className='text-3xl font-semibold'>
              {title}
            </h1>
            {target.kind === 'edit' ? (
              <IconButton
                label={`Delete ${
                  target.record.unreadable
                    ? UNREADABLE_LABEL
                    : recordTypeLabel(target.record.type)
                }`}
                onClick={() => setIsDeleteConfirmationVisible(true)}
              >
                <BsTrash className='text-app-danger h-7 w-7' />
              </IconButton>
            ) : (
              <IconButton label='Close' onClick={handleCancel}>
                <RxCross2 className='h-9 w-9' />
              </IconButton>
            )}
          </div>
        }
      >
        <div className='flex flex-col p-6'>
          <form onSubmit={handleSave}>
            <FormItem label='Type' error={errors.type?.message}>
              <Controller
                control={control}
                name='type'
                render={({ field: { onChange, value } }) => (
                  <Select
                    options={typeOptions.map((t) => ({
                      text: recordTypeLabel(t),
                      value: typeKey(t),
                    }))}
                    value={typeKey(value)}
                    onChange={(key) =>
                      onChange(typeOptions.find((t) => typeKey(t) === key))
                    }
                  />
                )}
              />
            </FormItem>

            <FormItem label='Value' error={errors.value?.message}>
              <Input
                className='bg-app-background'
                data-autofocus
                {...register('value')}
              />
            </FormItem>

            {type.kind === 'builtin' &&
              type.name === BuiltInRecordType.PASSWORD && (
                <GeneratePassword onAutofill={handleAutofill} />
              )}
          </form>
        </div>
      </Modal>

      {target.kind === 'edit' && (
        <ModalConfirmDelete
          isVisible={isDeleteConfirmationVisible}
          onConfirm={() => deleteRecord.mutate(target.record.id)}
          onClose={() => setIsDeleteConfirmationVisible(false)}
          text='Do you really want to delete this record? This process cannot be undone.'
          isLoading={deleteRecord.isPending}
        />
      )}
    </>
  )
}

export default RecordModal
