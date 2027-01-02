import { motion } from 'motion/react'
import { IconType } from 'react-icons'
import { FaInfoCircle } from 'react-icons/fa'
import { FaCircleCheck } from 'react-icons/fa6'
import { PiWarningCircleFill } from 'react-icons/pi'
import { RxCross2 } from 'react-icons/rx'
import { RxCrossCircled } from 'react-icons/rx'
import { Toast } from './types'
import IconButton from '@/components/commons/IconButton'

const TOAST_STYLE: Record<Toast, { icon: IconType; color: string }> = {
  [Toast.ERROR]: { icon: RxCrossCircled, color: '#f2355c' },
  [Toast.INFO]: { icon: FaInfoCircle, color: '#3086eb' },
  [Toast.SUCCESS]: { icon: FaCircleCheck, color: '#50d764' },
  [Toast.WARNING]: { icon: PiWarningCircleFill, color: '#f8c021' },
}

type TileProps = {
  type: Toast
  message: string
  onClose: () => void
}

const Tile = ({ type = Toast.SUCCESS, message = '', onClose }: TileProps) => {
  const { icon: Icon, color } = TOAST_STYLE[type]

  return (
    <motion.div
      className='pointer-events-auto grid h-fit w-full grid-cols-[auto_1fr] overflow-hidden rounded-md bg-white shadow-lg'
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
    >
      <div className='w-[10px]' style={{ backgroundColor: color }} />

      <div className='flex flex-col px-4 py-3'>
        <div className='grid grid-cols-[auto_1fr] items-center gap-x-4'>
          <Icon className='h-8 w-8' style={{ color }} />

          <div className='text-app-default'>
            <div className='flex items-center justify-between'>
              <p className='text-xl'>{type}</p>
              <IconButton
                label={`Dismiss ${type} notification`}
                onClick={onClose}
              >
                <RxCross2 className='h-7 w-7' />
              </IconButton>
            </div>

            <p className='text-sm text-slate-500'>{message}</p>
          </div>
        </div>
      </div>
    </motion.div>
  )
}

export default Tile
