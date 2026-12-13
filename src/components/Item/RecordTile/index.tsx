import { MouseEvent } from 'react'
import { BsCopy } from 'react-icons/bs'
import { IoEyeOutline, IoWarningOutline } from 'react-icons/io5'
import { useLocation, useNavigate } from 'react-router'
import { AppLocation } from '@/@types/commons'
import { Record } from '@/@types/records'
import { RecordModalProps } from '@/components/Item/RecordModal'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { RecordType, RelativeRoute } from '@/utils/constants/enums'
import { mc } from '@/utils/functions/commons'

type RecordTileProps = {
  itemId: number
  record: Record
  showValue: boolean
  onToggleValueDisplay: (id: number) => void
  onCopy: (text: string) => void
}

const RecordTile = ({
  record,
  showValue = true,
  onToggleValueDisplay,
  onCopy,
  itemId,
}: RecordTileProps) => {
  const navigate = useNavigate()
  const location = useLocation()
  const showVisibilityToggle =
    !record.unreadable &&
    (record.name === RecordType.PASSWORD || record.name === RecordType.PIN)

  const renderValue = (value: string) =>
    showValue
      ? value
      : value
          .split('')
          .map(() => '*')
          .join('')

  const handleToggleValueDisplay = (
    e: MouseEvent<HTMLButtonElement>,
    id: number
  ) => {
    e.stopPropagation()
    onToggleValueDisplay(id)
  }

  const handleCopyValue = (e: MouseEvent<HTMLButtonElement>, text: string) => {
    e.stopPropagation()
    onCopy(text)
  }

  const handleClickTile = () =>
    navigate(RelativeRoute.MODAL, {
      state: {
        props: { record, itemId },
        previousLocation: location,
      } satisfies AppLocation<RecordModalProps>,
    })

  return (
    <div
      className={mc(
        'flex flex-col gap-y-3 rounded-md bg-white p-4 hover:cursor-pointer',
        record.unreadable && 'bg-red-50 ring-1 ring-red-200'
      )}
      onClick={handleClickTile}
    >
      <div className='grid grid-cols-[1fr_auto]'>
        {record.unreadable ? (
          <p className='flex items-center gap-x-2 font-semibold text-red-700'>
            <IoWarningOutline className='text-app-danger h-5.5 w-5.5' />
            {UNREADABLE_LABEL}
          </p>
        ) : (
          <p className='font-semibold'>{record.name}</p>
        )}

        <div className='flex items-center gap-x-3'>
          {showVisibilityToggle && (
            <button
              onClick={(e) => handleToggleValueDisplay(e, record.id)}
              className='hover:cursor-pointer'
            >
              <IoEyeOutline className='h-7 w-7' />
            </button>
          )}
          {!record.unreadable && (
            <button
              onClick={(e) => handleCopyValue(e, record.value)}
              className='hover:cursor-pointer'
            >
              <BsCopy className='h-5.5 w-5.5' />
            </button>
          )}
        </div>
      </div>

      <div
        className={mc(
          'text-app-default focus-visible-app bg-app-background block w-full rounded-md p-2.5 text-sm',
          record.unreadable && 'bg-red-100 text-red-800'
        )}
      >
        {record.unreadable
          ? 'This record could not be decrypted. Open it to enter it again.'
          : renderValue(record.value)}
      </div>
    </div>
  )
}

export default RecordTile
