import { JSX, useRef } from 'react'
import { AnimatePresence } from 'motion/react'
import { FiEdit } from 'react-icons/fi'
import { ListedRecordType } from '@/@types/recordTypes'
import { IconButton, SwipeX } from '@/components/commons'
import { SwipeXRef } from '@/components/commons/SwipeX'
import { recordTypeLabel } from '@/utils/functions/recordTypes'

type YourTypeRowProps = {
  option: JSX.Element
  type: ListedRecordType
  editId: string
  onEdit: (type: ListedRecordType) => void
  // Swiped far enough to ask. `slideBack` puts the row back if you say no.
  onSwipe: (type: ListedRecordType, slideBack: () => void) => void
  onSwipeBack: () => void
}

const YourTypeRow = ({
  option,
  type,
  editId,
  onEdit,
  onSwipe,
  onSwipeBack,
}: YourTypeRowProps) => {
  const swipeRef = useRef<SwipeXRef>(null)

  return (
    // A draggable element signs up with the AnimatePresence around it and never
    // signs off. Without one of its own, a row that has gone would keep the
    // sheet from ever closing.
    <AnimatePresence>
      <SwipeX
        ref={swipeRef}
        className='min-h-0 rounded-none'
        onTrigger={() => onSwipe(type, () => swipeRef.current?.reset())}
        onRevertTrigger={onSwipeBack}
      >
        <div className='grid grid-cols-[minmax(0,1fr)_auto] items-center gap-x-4 bg-white'>
          {option}
          <IconButton
            id={editId}
            label={`Edit ${recordTypeLabel(type)}`}
            className='focus-visible:-outline-offset-2'
            onClick={() => onEdit(type)}
          >
            <FiEdit className='h-6 w-6 text-slate-500' />
          </IconButton>
        </div>
      </SwipeX>
    </AnimatePresence>
  )
}

export default YourTypeRow
