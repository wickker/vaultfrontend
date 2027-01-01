import { RefObject, useEffect } from 'react'
import useLatest from './useLatest'

const useClickOutside = <T extends Node>(
  ref: RefObject<T | null>,
  cb: () => void
) => {
  const latestCb = useLatest(cb)

  useEffect(() => {
    const handleClickOutside = (event: MouseEvent) => {
      if (
        ref.current &&
        event.target instanceof Node &&
        !ref.current.contains(event.target)
      ) {
        latestCb.current()
      }
    }
    document.addEventListener('mousedown', handleClickOutside)

    return () => {
      document.removeEventListener('mousedown', handleClickOutside)
    }
  }, [ref, latestCb])
}

export default useClickOutside
