import { Score } from './strength'
import { mc } from '@/utils/functions/commons'

const COLORS = [
  'bg-slate-300',
  'bg-red-500',
  'bg-orange-400',
  'bg-lime-500',
  'bg-green-600',
]

const StrengthMeter = ({ score }: { score: Score }) => (
  <div
    role='meter'
    aria-label='Password strength'
    aria-valuemin={0}
    aria-valuemax={4}
    aria-valuenow={score}
    className='grid grid-cols-4 gap-x-1'
  >
    {[1, 2, 3, 4].map((segment) => (
      <div
        key={segment}
        className={mc(
          'h-1.5 rounded-full bg-slate-200',
          segment <= score && COLORS[score]
        )}
      />
    ))}
  </div>
)

export default StrengthMeter
