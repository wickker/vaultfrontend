import { useRef, useState } from 'react'
import { DateTime } from 'luxon'
import { FiEdit } from 'react-icons/fi'
import { useNavigate } from 'react-router'
import { Item } from '@/@types/items'
import { IconButton, ModalConfirmDelete, SwipeX } from '@/components/commons'
import { SwipeXRef } from '@/components/commons/SwipeX'
import { useDeleteItem } from '@/hooks/queries/useItem'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { CategoryColor } from '@/utils/constants/enums'
import { itemPath } from '@/utils/functions/items'

type ItemTileProps = {
  item: Item
  categoryInitials?: string
  categoryColor?: string
  onEdit: () => void
}

const ItemTile = ({
  item,
  categoryColor = CategoryColor.YELLOW,
  categoryInitials,
  onEdit,
}: ItemTileProps) => {
  const [isDeleteConfirmationVisible, setIsDeleteConfirmationVisible] =
    useState(false)
  const navigate = useNavigate()
  const swipeRef = useRef<SwipeXRef>(null)
  const deleteItem = useDeleteItem(() => {
    swipeRef.current?.reset()
    setIsDeleteConfirmationVisible(false)
  })

  const handleCancelDelete = () => {
    setIsDeleteConfirmationVisible(false)
    swipeRef.current?.reset()
  }

  const name = item.unreadable ? UNREADABLE_LABEL : item.name
  const handleClickTile = () => void navigate(itemPath(item.id))

  return (
    <>
      <SwipeX
        onTrigger={() => setIsDeleteConfirmationVisible(true)}
        onRevertTrigger={() => setIsDeleteConfirmationVisible(false)}
        ref={swipeRef}
      >
        <div className='relative grid h-[80px] grid-cols-[auto_1fr_auto] items-center gap-x-3 rounded-md bg-white p-4 text-left'>
          <div
            className='flex h-12 w-12 items-center justify-center rounded-full text-xl text-white'
            style={{
              backgroundColor: categoryColor,
            }}
          >
            {categoryInitials}
          </div>

          <div className='flex w-0 min-w-full flex-col gap-y-0.5'>
            {/* The overlay makes the whole tile the click target. */}
            <button
              type='button'
              className='text-app-default truncate text-left font-semibold after:absolute after:inset-0 after:rounded-md hover:cursor-pointer focus-visible:outline-none focus-visible:after:ring-2 focus-visible:after:ring-slate-300 focus-visible:after:ring-inset'
              onClick={handleClickTile}
            >
              {name}
            </button>
            <p className='truncate text-sm text-slate-500'>
              {DateTime.fromJSDate(new Date(item.created_at)).toFormat(
                'd MMM yyyy'
              )}
            </p>
          </div>

          <IconButton
            label={`Edit ${name}`}
            className='relative'
            onClick={onEdit}
          >
            <FiEdit className='h-6 w-6 text-slate-500' />
          </IconButton>
        </div>
      </SwipeX>

      <ModalConfirmDelete
        isVisible={isDeleteConfirmationVisible}
        onConfirm={() => deleteItem.mutate(item.id)}
        onClose={handleCancelDelete}
        text='Do you really want to delete this item? All associated records will be deleted as well and this process cannot be undone.'
        isLoading={deleteItem.isPending}
      />
    </>
  )
}

export default ItemTile
