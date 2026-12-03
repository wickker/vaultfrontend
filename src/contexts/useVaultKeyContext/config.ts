import { parseAutoLockSeconds } from './idle'
import Config from '@/configs'

export const AUTO_LOCK_SECONDS = parseAutoLockSeconds(
  Config.VITE_AUTO_LOCK_SECONDS
)
