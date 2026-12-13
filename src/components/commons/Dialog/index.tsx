import { PropsWithChildren, useRef } from 'react'
import { motion } from 'motion/react'
import useDialog from '@/hooks/useDialog'

type DialogProps = {
  onClose: () => void
  describedBy?: string
  id?: string
} & (
  | { labelledBy: string; label?: undefined }
  | { label: string; labelledBy?: undefined }
) &
  PropsWithChildren

// The full-screen fade-in shell of every modal surface. It is the dialog:
// `useDialog` gives it focus handling, Tab containment and Escape.
const Dialog = ({
  onClose,
  label,
  labelledBy,
  describedBy,
  id,
  children,
}: DialogProps) => {
  const ref = useRef<HTMLDivElement>(null)
  useDialog(ref, onClose)

  return (
    <motion.div
      className='fixed inset-0 flex justify-center outline-none'
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      transition={{ duration: 0.25 }}
      ref={ref}
      id={id}
      role='dialog'
      aria-modal='true'
      aria-label={label}
      aria-labelledby={labelledBy}
      aria-describedby={describedBy}
      tabIndex={-1}
    >
      {children}
    </motion.div>
  )
}

export default Dialog
