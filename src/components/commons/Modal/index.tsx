import { JSX, PropsWithChildren } from 'react'
import { AnimatePresence } from 'motion/react'
import { createPortal } from 'react-dom'
import Dialog from '@/components/commons/Dialog'

type ModalProps = {
  isVisible: boolean
  titleId: string
  onClose: () => void
  header?: JSX.Element
  footer?: JSX.Element
} & PropsWithChildren

const Modal = ({
  isVisible = false,
  titleId,
  onClose,
  header,
  footer,
  children,
}: ModalProps) => {
  return createPortal(
    <AnimatePresence>
      {isVisible && (
        <Dialog labelledBy={titleId} onClose={onClose}>
          <div className='font-noto-sans grid w-md max-w-md grid-rows-[auto_1fr_auto] overflow-hidden bg-white'>
            {header ?? <div />}

            {children}

            {footer ?? <div />}
          </div>
        </Dialog>
      )}
    </AnimatePresence>,
    document.body
  )
}

export default Modal
