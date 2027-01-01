import { BaseSyntheticEvent, useEffect, useId, useRef, useState } from 'react'
import { zodResolver } from '@hookform/resolvers/zod'
import { Controller, useForm } from 'react-hook-form'
import { BsTrash } from 'react-icons/bs'
import { RxCross2 } from 'react-icons/rx'
import { Navigate, useNavigate } from 'react-router'
import { Category, CategoryFormSchema } from '@/@types/categories'
import { CategoryModalStateSchema } from '@/@types/commons'
import {
  FormItem,
  IconButton,
  Input,
  Modal,
  ModalConfirmDelete,
  ModalFooter,
} from '@/components/commons'
import {
  useCreateCategory,
  useDeleteCategory,
  useUpdateCategory,
} from '@/hooks/queries/useCategory'
import { useModalTarget } from '@/hooks/useModal'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { CategoryColor } from '@/utils/constants/enums'
import { QUERY_KEYS } from '@/utils/constants/queryKeys'
import { mc } from '@/utils/functions/commons'

type CategoryTarget = { kind: 'create' } | { kind: 'edit'; category: Category }

const CategoryModal = () => {
  const { previousLocation, target } = useModalTarget(
    CategoryModalStateSchema,
    (modal, queryClient): CategoryTarget | undefined => {
      if (modal.kind === 'create') return modal
      const category = queryClient
        .getQueryData(QUERY_KEYS.GET_CATEGORIES)
        ?.find((c) => c.id === modal.id)
      return category && { kind: 'edit', category }
    }
  )

  if (!target) return <Navigate to={previousLocation} replace />

  return <CategoryForm target={target} />
}

const CategoryForm = ({ target }: { target: CategoryTarget }) => {
  'use no memo' // react-hook-form needs register() to run on every render

  const [isDeleteConfirmationVisible, setIsDeleteConfirmationVisible] =
    useState(false)

  const navigate = useNavigate()
  const defaultValues =
    target.kind === 'edit'
      ? { name: target.category.name, color: target.category.color }
      : { name: '', color: CategoryColor.YELLOW }
  const {
    control,
    register,
    handleSubmit,
    formState: { errors },
    reset,
  } = useForm({
    resolver: zodResolver(CategoryFormSchema),
    values: defaultValues,
  })
  const firstInputRef = useRef<HTMLInputElement | null>(null)
  const { ref, ...rest } = register('name')
  const titleId = useId()
  const title = target.kind === 'edit' ? 'Update Category' : 'Add Category'

  const createCategory = useCreateCategory(handleCancel, handleCancel)
  const updateCategory = useUpdateCategory(handleCancel)
  const deleteCategory = useDeleteCategory(() => {
    setIsDeleteConfirmationVisible(false)
    handleCancel()
  })

  const handleSave = (e?: BaseSyntheticEvent) => {
    void handleSubmit((d) => {
      if (target.kind === 'create') {
        createCategory.mutate(d)
        return
      }
      updateCategory.mutate({
        id: target.category.id,
        name: d.name,
        color: d.color,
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
            isSaveLoading={createCategory.isPending || updateCategory.isPending}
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
                  target.category.unreadable
                    ? UNREADABLE_LABEL
                    : target.category.name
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

          <FormItem group label='Color' error={errors.color?.message}>
            <Controller
              control={control}
              name='color'
              render={({ field: { onChange, value } }) => (
                <div className='mt-3 grid grid-cols-4 place-items-center items-center gap-x-2 gap-y-5'>
                  {Object.entries(CategoryColor).map(([colorName, color]) => {
                    const isSelected = color === value

                    return (
                      <button
                        type='button'
                        aria-label={
                          colorName[0] + colorName.slice(1).toLowerCase()
                        }
                        aria-pressed={isSelected}
                        className={mc(
                          'h-14 w-14 rounded-full hover:cursor-pointer',
                          isSelected && 'ring-2 ring-slate-300 ring-offset-2'
                        )}
                        key={color}
                        style={{
                          backgroundColor: color,
                        }}
                        onClick={() => onChange(color)}
                      />
                    )
                  })}
                </div>
              )}
            />
          </FormItem>
        </div>
      </Modal>

      {target.kind === 'edit' && (
        <ModalConfirmDelete
          isVisible={isDeleteConfirmationVisible}
          onConfirm={() => deleteCategory.mutate(target.category.id)}
          onClose={() => setIsDeleteConfirmationVisible(false)}
          text='Do you really want to delete this category? This process cannot be undone. Category may only be deleted if there are no items associated with it.'
          isLoading={deleteCategory.isPending}
        />
      )}
    </>
  )
}

export default CategoryModal
