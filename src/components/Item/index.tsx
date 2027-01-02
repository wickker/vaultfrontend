import { useState } from 'react'
import { FaPlus } from 'react-icons/fa6'
import { IoChevronBack } from 'react-icons/io5'
import { RiLoader4Line } from 'react-icons/ri'
import { useNavigate, useParams } from 'react-router'
import RecordTile from './RecordTile'
import { RecordModalState } from '@/@types/commons'
import { Record } from '@/@types/records'
import { Button, NoItemsYet, Page } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import Fallback from '@/components/Fallback'
import { useToastContext } from '@/contexts/useToastContext/context'
import { useRecordsByItemQuery } from '@/hooks/queries/useRecord'
import { useOpenModal } from '@/hooks/useModal'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { Route } from '@/utils/constants/enums'
import { copyToClipboard } from '@/utils/functions/commons'
import { parseItemId } from '@/utils/functions/items'
import { isValueHidden } from '@/utils/functions/recordTypes'

const isSecret = (r: Record) => !r.unreadable && isValueHidden(r.type)

const Item = () => {
  const itemId = parseItemId(useParams().id)
  if (itemId === undefined) return <Fallback />
  return <ItemPage itemId={itemId} />
}

const ItemPage = ({ itemId }: { itemId: number }) => {
  const [revealedIds, setRevealedIds] = useState(new Set<number>())
  const { toast } = useToastContext()
  const navigate = useNavigate()
  const openModal = useOpenModal<RecordModalState>()
  const getRecords = useRecordsByItemQuery(itemId)
  const hasRecords = getRecords.isSuccess && getRecords.data.records.length > 0

  // A record that stops being hidden forgets that you revealed it, so turning
  // Hide value back on hides it.
  const shownNow = getRecords.data?.records.filter(
    (r) => revealedIds.has(r.id) && !isSecret(r)
  )
  if (shownNow?.length)
    setRevealedIds((prev) => {
      const next = new Set(prev)
      shownNow.forEach((r) => next.delete(r.id))
      return next
    })

  const handleGoBack = () => void navigate(Route.DASHBOARD)

  const toggleValueDisplay = (id: number) =>
    setRevealedIds((prev) => {
      const next = new Set(prev)
      if (!next.delete(id)) next.add(id)
      return next
    })

  const handleAddRecord = () => openModal({ kind: 'create' })

  const renderRecords = () => {
    if (getRecords.isFetching)
      return (
        <div className='bg-app-background flex h-full w-full items-center justify-center'>
          <RiLoader4Line className='h-10 w-10 animate-spin text-slate-400' />
        </div>
      )

    if (!hasRecords) return <NoItemsYet entityName='records' />

    return (
      <div className='bg-app-background scrollbar flex h-full w-full flex-col gap-y-3 overflow-y-auto px-6 pt-6 pb-22'>
        {getRecords.data.records.map((record) => (
          <RecordTile
            record={record}
            showValue={!isSecret(record) || revealedIds.has(record.id)}
            onToggleValueDisplay={toggleValueDisplay}
            onCopy={(text) => void copyToClipboard(text, toast)}
            key={record.id}
          />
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
          <h1 className='truncate text-3xl font-semibold'>
            {getRecords.data?.unreadable
              ? UNREADABLE_LABEL
              : getRecords.data?.name || ''}
          </h1>
        </div>
      }
      className='relative'
    >
      {renderRecords()}

      <div className='absolute right-0 bottom-0 p-6'>
        <Button
          aria-label='Add record'
          icon={<FaPlus className='h-5 w-5' />}
          className='rounded-full p-2'
          onClick={handleAddRecord}
          disabled={getRecords.isFetching}
        />
      </div>
    </Page>
  )
}

export default Item
