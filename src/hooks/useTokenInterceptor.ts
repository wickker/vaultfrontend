import { useLayoutEffect } from 'react'
import { useAuth } from '@clerk/clerk-react'
import { installTokenInterceptor } from '@/services'

// A layout effect runs before every passive effect, so it is in place before
// any query fires its first request.
const useTokenInterceptor = () => {
  const { getToken } = useAuth()

  useLayoutEffect(() => installTokenInterceptor(() => getToken()), [getToken])
}

export default useTokenInterceptor
