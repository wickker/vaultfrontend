import { JSX, MouseEvent, PropsWithChildren, useRef } from 'react'
import { AnimatePresence, motion } from 'motion/react'
import { createPortal } from 'react-dom'
import { RxCross2 } from 'react-icons/rx'
import Dialog from '@/components/commons/Dialog'
import IconButton from '@/components/commons/IconButton'
import { mc } from '@/utils/functions/commons'

type MenuProps = {
  isVisible: boolean
  label: string
  onClose: () => void
  className?: string
  footer?: JSX.Element
  title?: string
  // Takes the close button's place. Escape and the backdrop still close.
  action?: JSX.Element
  bodyClassName?: string
} & PropsWithChildren

const Menu = ({
  isVisible = false,
  label,
  onClose,
  children,
  className,
  footer,
  title,
  action,
  bodyClassName,
}: MenuProps) => {
  const backdropRef = useRef<HTMLDivElement>(null)

  // Only a press on the sheet's own backdrop closes it. A toast or another
  // dialog is outside the sheet too, and pressing one must leave it open.
  const closeFromBackdrop = (e: MouseEvent<HTMLDivElement>) => {
    if (e.target !== e.currentTarget && e.target !== backdropRef.current) return
    // The press would take focus from wherever onClose puts it.
    e.preventDefault()
    onClose()
  }

  const close = (e: MouseEvent<HTMLButtonElement>) => {
    e.stopPropagation()
    onClose()
  }

  return createPortal(
    <AnimatePresence>
      {isVisible && (
        <Dialog label={label} onClose={onClose} onMouseDown={closeFromBackdrop}>
          <div
            className='font-noto-sans relative h-full w-md max-w-md bg-[rgba(0,0,0,0.7)]'
            ref={backdropRef}
          >
            <motion.div
              className={mc(
                'absolute bottom-0 flex h-fit w-full flex-col rounded-t-lg bg-white opacity-100',
                className
              )}
              initial={{ y: 100 }}
              animate={{ y: 0 }}
              transition={{ duration: 0.25, ease: 'linear' }}
            >
              <div
                className={mc(
                  'flex items-center justify-end px-6 pt-6',
                  title && 'text-app-default justify-between'
                )}
              >
                {title && <h1 className='text-3xl font-semibold'>{title}</h1>}
                {action ?? (
                  <IconButton
                    label='Close'
                    className='text-app-default'
                    onClick={close}
                  >
                    <RxCross2 className='h-8 w-8' />
                  </IconButton>
                )}
              </div>

              <div className={mc('px-6 pb-6', bodyClassName)}>{children}</div>

              {footer}
            </motion.div>
          </div>
        </Dialog>
      )}
    </AnimatePresence>,
    document.body
  )
}

export default Menu
