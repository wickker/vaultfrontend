import { BaseSyntheticEvent, useEffect, useId, useRef, useState } from 'react'
import { zodResolver } from '@hookform/resolvers/zod'
import { useForm, Controller } from 'react-hook-form'
import { BsTrash } from 'react-icons/bs'
import { RxCross2 } from 'react-icons/rx'
import { Navigate, useNavigate } from 'react-router'
import { Category } from '@/@types/categories'
import { ItemModalStateSchema } from '@/@types/commons'
import { Item, ItemFormSchema } from '@/@types/items'
import {
  FormItem,
  IconButton,
  Input,
  Modal,
  ModalConfirmDelete,
  Select,
  ModalFooter,
} from '@/components/commons'
import CategoryTile from '@/components/Main/Dashboard/CategoryTile'
import {
  useCreateItem,
  useDeleteItem,
  useUpdateItem,
} from '@/hooks/queries/useItem'
import { useModalTarget } from '@/hooks/useModal'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'

type ItemTarget = (
  | { kind: 'create'; categoryId: number }
  | { kind: 'edit'; item: Item }
) & { categories: Array<Category> }

const ItemModal = () => {
  const { previousLocation, target } = useModalTarget(
    ItemModalStateSchema,
    (modal, queryClient): ItemTarget | undefined => {
      const categories = queryClient.getQueryData(QUERY_KEYS.GET_CATEGORIES)
      if (!categories) return undefined
      if (modal.kind === 'create') return { ...modal, categories }
      const item = queryClient
        .getQueryData(QUERY_KEYS.GET_ITEMS)
        ?.find((i) => i.id === modal.id)
      return item && { kind: 'edit', item, categories }
    }
  )

  if (!target) return <Navigate to={previousLocation} replace />

  return <ItemForm target={target} />
}

const ItemForm = ({ target }: { target: ItemTarget }) => {
  'use no memo' // react-hook-form needs register() to run on every render

  const [isDeleteConfirmationVisible, setIsDeleteConfirmationVisible] =
    useState(false)

  const defaultValues =
    target.kind === 'edit'
      ? { name: target.item.name, category_id: target.item.category_id }
      : { name: '', category_id: target.categoryId }
  const {
    register,
    handleSubmit,
    formState: { errors },
    reset,
    control,
  } = useForm({
    resolver: zodResolver(ItemFormSchema),
    values: defaultValues,
  })
  const firstInputRef = useRef<HTMLInputElement | null>(null)
  const { ref, ...rest } = register('name')
  const navigate = useNavigate()
  const titleId = useId()
  const title = target.kind === 'edit' ? 'Update Item' : 'Add Item'

  const createItem = useCreateItem(handleCancel, handleCancel)
  const updateItem = useUpdateItem(handleCancel)
  const deleteItem = useDeleteItem(() => {
    setIsDeleteConfirmationVisible(false)
    handleCancel()
  })
  const categoryOptions = target.categories.map((c) => ({
    text: (
      <CategoryTile
        name={c.unreadable ? UNREADABLE_LABEL : c.name}
        color={c.color}
      />
    ),
    value: c.id,
  }))

  const handleSave = (e?: BaseSyntheticEvent) => {
    void handleSubmit((d) => {
      if (target.kind === 'create') {
        createItem.mutate(d)
        return
      }
      updateItem.mutate({
        id: target.item.id,
        name: d.name,
        category_id: d.category_id,
      })
    })(e)
  }

  function handleCancel() {
    reset(defaultValues)
    void navigate(-1)
  }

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
            isSaveLoading={createItem.isPending || updateItem.isPending}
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
                  target.item.unreadable ? UNREADABLE_LABEL : target.item.name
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
            <FormItem label='Name' error={errors.name?.message}>
              <Input
                className='bg-app-background'
                {...rest}
                ref={(e) => {
                  ref(e)
                  firstInputRef.current = e
                }}
              />
            </FormItem>

            <FormItem label='Category' error={errors.category_id?.message}>
              <Controller
                control={control}
                name='category_id'
                render={({ field: { onChange, value } }) => (
                  <Select
                    options={categoryOptions}
                    value={value}
                    onChange={onChange}
                  />
                )}
              />
            </FormItem>
          </form>
        </div>
      </Modal>

      {target.kind === 'edit' && (
        <ModalConfirmDelete
          isVisible={isDeleteConfirmationVisible}
          onConfirm={() => deleteItem.mutate(target.item.id)}
          onClose={() => setIsDeleteConfirmationVisible(false)}
          text='Do you really want to delete this item? All associated records will be deleted as well and this process cannot be undone.'
          isLoading={deleteItem.isPending}
        />
      )}
    </>
  )
}

export default ItemModal
