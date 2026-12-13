import { BsCopy } from 'react-icons/bs'
import { IoEyeOutline, IoWarningOutline } from 'react-icons/io5'
import { RecordModalState } from '@/@types/commons'
import { Record } from '@/@types/records'
import { IconButton } from '@/components/commons'
import { useOpenModal } from '@/hooks/useModal'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { RecordType } from '@/utils/constants/enums'
import { mc } from '@/utils/functions/commons'

type RecordTileProps = {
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
}: RecordTileProps) => {
  const openModal = useOpenModal<RecordModalState>()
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

  const name = record.unreadable ? UNREADABLE_LABEL : record.name
  const handleClickTile = () => openModal({ kind: 'edit', id: record.id })

  return (
    <div
      className={mc(
        'relative flex flex-col gap-y-3 rounded-md bg-white p-4',
        record.unreadable && 'bg-red-50 ring-1 ring-red-200'
      )}
    >
      <div className='grid grid-cols-[1fr_auto]'>
        {/* The overlay makes the whole tile the click target. */}
        <button
          type='button'
          className={mc(
            'self-start text-left font-semibold after:absolute after:inset-0 after:rounded-md hover:cursor-pointer focus-visible:outline-none focus-visible:after:ring-2 focus-visible:after:ring-slate-300',
            record.unreadable && 'flex items-center gap-x-2 text-red-700'
          )}
          onClick={handleClickTile}
        >
          {record.unreadable && (
            <IoWarningOutline className='text-app-danger h-5.5 w-5.5' />
          )}
          {name}
        </button>

        <div className='flex items-center gap-x-3'>
          {showVisibilityToggle && (
            <IconButton
              label={`Show ${name}`}
              aria-pressed={showValue}
              className='relative'
              onClick={() => onToggleValueDisplay(record.id)}
            >
              <IoEyeOutline className='h-7 w-7' />
            </IconButton>
          )}
          {!record.unreadable && (
            <IconButton
              label={`Copy ${name}`}
              className='relative'
              onClick={() => onCopy(record.value)}
            >
              <BsCopy className='h-5.5 w-5.5' />
            </IconButton>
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
