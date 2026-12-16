import { FaPlus } from 'react-icons/fa6'
import { FiEdit } from 'react-icons/fi'
import { IoChevronBack } from 'react-icons/io5'
import { RiLoader4Line } from 'react-icons/ri'
import { useNavigate } from 'react-router'
import { CategoryModalState } from '@/@types/commons'
import { Button, IconButton, Page } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import { useCategoriesQuery } from '@/hooks/queries/useCategory'
import { useOpenModal } from '@/hooks/useModal'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { Route } from '@/utils/constants/enums'

const Categories = () => {
  const navigate = useNavigate()
  const openModal = useOpenModal<CategoryModalState>()
  const getCategories = useCategoriesQuery()
  const categories = getCategories.data ?? []

  const handleGoBack = () => {
    void navigate(Route.PROFILE)
  }

  const handleAddCategory = () => openModal({ kind: 'create' })

  const handleEditCategory = (id: number) => openModal({ kind: 'edit', id })

  const renderCategories = () => {
    if (getCategories.isFetching)
      return (
        <div className='bg-app-background flex h-full w-full items-center justify-center'>
          <RiLoader4Line className='h-10 w-10 animate-spin text-slate-400' />
        </div>
      )

    return (
      <div className='bg-app-background scrollbar flex h-full w-full flex-col gap-y-3 overflow-y-auto px-6 pt-6 pb-22'>
        {categories.map((c) => (
          <div
            className='grid grid-cols-[auto_1fr_auto] items-center gap-x-3 rounded-md bg-white p-4'
            key={c.id}
          >
            <div
              className='h-5 w-5 rounded-full'
              style={{
                backgroundColor: c.color,
              }}
            />

            <p className='text-app-default truncate text-base font-semibold'>
              {c.unreadable ? UNREADABLE_LABEL : c.name}
            </p>

            <IconButton
              label={`Edit ${c.unreadable ? UNREADABLE_LABEL : c.name}`}
              onClick={() => handleEditCategory(c.id)}
            >
              <FiEdit className='h-6 w-6 text-slate-500' />
            </IconButton>
          </div>
        ))}
      </div>
    )
  }

  return (
    <Page
      hideFooter
      header={
        <div className='bg-app-background flex w-0 min-w-full items-center gap-x-6 p-6'>
          <Button
            aria-label='Back'
            icon={<IoChevronBack className='h-5 w-5' />}
            className='rounded-full p-2'
            variant={ButtonVariant.SECONDARY}
            onClick={handleGoBack}
          />
          <h1 className='truncate text-3xl font-semibold'>Categories</h1>
        </div>
      }
      className='relative'
    >
      {renderCategories()}

      <div className='absolute right-0 bottom-0 p-6'>
        <Button
          aria-label='Add category'
          icon={<FaPlus className='h-5 w-5' />}
          className='rounded-full p-2'
          onClick={handleAddCategory}
          disabled={getCategories.isFetching}
        />
      </div>
    </Page>
  )
}

export default Categories
