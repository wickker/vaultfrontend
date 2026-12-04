import { Score } from './strength'
import { mc } from '@/utils/functions/commons'

const COLORS = [
  'bg-slate-300',
  'bg-red-500',
  'bg-orange-400',
  'bg-lime-500',
  'bg-green-600',
]

type StrengthMeterProps = { score: Score; hasPassword: boolean }

const StrengthMeter = ({ score, hasPassword }: StrengthMeterProps) => {
  const level = hasPassword ? Math.max(score, 1) : 0

  return (
    <div
      role='meter'
      aria-label='Password strength'
      aria-valuemin={0}
      aria-valuemax={4}
      aria-valuenow={score}
      className='mt-[6px] grid grid-cols-4 gap-x-1'
    >
      {[1, 2, 3, 4].map((segment) => (
        <div
          key={segment}
          className={mc(
            'h-1.5 rounded-full bg-slate-200',
            segment <= level && COLORS[level]
          )}
        />
      ))}
    </div>
  )
}

export default StrengthMeter
