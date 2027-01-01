import { BaseSyntheticEvent, useEffect, useId, useRef, useState } from 'react'
import { zodResolver } from '@hookform/resolvers/zod'
import { useForm, useWatch, Controller } from 'react-hook-form'
import { BsTrash } from 'react-icons/bs'
import { RxCross2 } from 'react-icons/rx'
import { Navigate, useNavigate, useParams } from 'react-router'
import { RecordModalStateSchema } from '@/@types/commons'
import { Record, RecordFormSchema } from '@/@types/records'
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
import { RecordType } from '@/utils/constants/enums'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import { parseItemId } from '@/utils/functions/items'

type RecordTarget = { kind: 'create' } | { kind: 'edit'; record: Record }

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
  const defaultValues =
    target.kind === 'edit' && !target.record.unreadable
      ? { name: target.record.name, value: target.record.value }
      : {
          name: RecordType.PASSWORD,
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
  const firstInputRef = useRef<HTMLInputElement | null>(null)
  const { ref, ...rest } = register('value')
  const name = useWatch({ control, name: 'name' })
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
        createRecord.mutate({ name: d.name, value: d.value, item_id: itemId })
        return
      }
      updateRecord.mutate({
        id: target.record.id,
        name: d.name,
        value: d.value,
      })
    })(e)
  }

  function handleCancel() {
    reset(defaultValues)
    void navigate(-1)
  }

  const handleAutofill = (v: string) => setValue('value', v)

  useEffect(() => {
    if (firstInputRef.current) firstInputRef.current.focus()
  }, [])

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
                    : target.record.name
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
            <FormItem label='Type' error={errors.name?.message}>
              <Controller
                control={control}
                name='name'
                render={({ field: { onChange, value } }) => (
                  <Select<RecordType>
                    options={Object.values(RecordType).map((r) => ({
                      text: r,
                      value: r,
                    }))}
                    value={value}
                    onChange={onChange}
                  />
                )}
              />
            </FormItem>

            <FormItem label='Value' error={errors.value?.message}>
              <Input
                className='bg-app-background'
                {...rest}
                ref={(e) => {
                  ref(e)
                  firstInputRef.current = e
                }}
              />
            </FormItem>

            {name === RecordType.PASSWORD && (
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
