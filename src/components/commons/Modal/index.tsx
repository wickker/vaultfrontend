import { PropsWithChildren } from 'react'
import { AnimatePresence } from 'motion/react'
import { createPortal } from 'react-dom'
import Dialog from '../Dialog'

type ModalProps = {
  isVisible: boolean
  // The id of the element in `header` that holds the title.
  titleId: string
  onClose: () => void
  header?: JSX.Element
  footer?: JSX.Element
} & PropsWithChildren

const Modal = ({
  isVisible = false,
  titleId,
  onClose,
  header = <div />,
  footer = <div />,
  children,
}: ModalProps) => {
  return createPortal(
    <AnimatePresence>
      {isVisible && (
        <Dialog labelledBy={titleId} onClose={onClose}>
          <div className='font-noto-sans grid w-md max-w-md grid-rows-[auto_1fr_auto] overflow-hidden bg-white'>
            {header}

            {children}

            {footer}
          </div>
        </Dialog>
      )}
    </AnimatePresence>,
    document.body
  )
}

export default Modal
