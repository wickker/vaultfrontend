import { useId } from 'react'
import { AnimatePresence } from 'motion/react'
import { createPortal } from 'react-dom'
import { RxCrossCircled } from 'react-icons/rx'
import { RxCross2 } from 'react-icons/rx'
import { Button, IconButton } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import Dialog from '@/components/commons/Dialog'

type ModalConfirmDeleteProps = {
  isVisible: boolean
  text: string
  onClose: () => void
  onConfirm: () => void
  isLoading?: boolean
}
const ModalConfirmDelete = ({
  isVisible = false,
  onClose,
  onConfirm,
  text = '',
  isLoading = false,
}: ModalConfirmDeleteProps) => {
  const titleId = useId()
  const textId = useId()

  return createPortal(
    <AnimatePresence>
      {isVisible && (
        <Dialog
          labelledBy={titleId}
          describedBy={textId}
          onClose={onClose}
          id='modal-confirm-delete'
        >
          <div className='font-noto-sans flex w-md max-w-md items-center justify-center overflow-hidden bg-[rgba(0,0,0,0.7)] p-6'>
            <div className='flex h-fit w-full flex-col items-center rounded-md bg-white p-6'>
              <div className='mb-2 flex w-full items-center justify-end'>
                <IconButton label='Close' onClick={onClose}>
                  <RxCross2 className='h-6 w-6' />
                </IconButton>
              </div>

              <RxCrossCircled className='text-app-danger mb-3 h-20 w-20' />
              <h1 id={titleId} className='mb-3 text-lg'>
                Are you sure?
              </h1>
              <p
                id={textId}
                className='mb-10 text-center text-sm text-slate-500'
              >
                {text}
              </p>

              <div className='flex w-full items-center justify-around'>
                <Button variant={ButtonVariant.SECONDARY} onClick={onClose}>
                  Cancel
                </Button>
                <Button onClick={onConfirm} isLoading={isLoading}>
                  Delete
                </Button>
              </div>
            </div>
          </div>
        </Dialog>
      )}
    </AnimatePresence>,
    document.body
  )
}

export default ModalConfirmDelete
