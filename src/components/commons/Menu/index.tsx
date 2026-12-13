import { MouseEvent, PropsWithChildren, useRef } from 'react'
import { AnimatePresence, motion } from 'motion/react'
import { createPortal } from 'react-dom'
import { RxCross2 } from 'react-icons/rx'
import Dialog from '../Dialog'
import IconButton from '../IconButton'
import useClickOutside from '@/hooks/useClickOutside'
import { mc } from '@/utils/functions/commons'

type MenuProps = {
  isVisible: boolean
  // What the sheet is for, read by a screen reader when it opens.
  label: string
  onClose: () => void
  className?: string
  footer?: JSX.Element
} & PropsWithChildren

const Menu = ({
  isVisible = false,
  label,
  onClose,
  children,
  className,
  footer,
}: MenuProps) => {
  const clickOutsideRef = useRef<HTMLDivElement>(null)
  useClickOutside(clickOutsideRef, onClose)

  const close = (e: MouseEvent<HTMLButtonElement>) => {
    e.stopPropagation()
    onClose()
  }

  return createPortal(
    <AnimatePresence>
      {isVisible && (
        <Dialog label={label} onClose={onClose}>
          <div className='font-noto-sans relative h-full w-md max-w-md bg-[rgba(0,0,0,0.7)]'>
            <motion.div
              className={mc(
                'absolute bottom-0 flex h-fit w-full flex-col rounded-t-lg bg-white opacity-100',
                className
              )}
              initial={{ y: 100 }}
              animate={{ y: 0 }}
              transition={{ duration: 0.25, ease: 'linear' }}
              ref={clickOutsideRef}
            >
              <div className='flex items-center justify-end px-6 pt-6'>
                <IconButton
                  label='Close'
                  className='text-app-default'
                  onClick={close}
                >
                  <RxCross2 className='h-8 w-8' />
                </IconButton>
              </div>

              <div className='px-6 pb-6'>{children}</div>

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
