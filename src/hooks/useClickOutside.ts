import { RefObject, useEffect, useEffectEvent } from 'react'

const useClickOutside = <T extends Node>(
  ref: RefObject<T | null>,
  cb: () => void
) => {
  const onClickOutside = useEffectEvent(cb)

  useEffect(() => {
    const handleClickOutside = (event: MouseEvent) => {
      if (
        ref.current &&
        event.target instanceof Node &&
        !ref.current.contains(event.target)
      ) {
        onClickOutside()
      }
    }
    document.addEventListener('mousedown', handleClickOutside)

    return () => {
      document.removeEventListener('mousedown', handleClickOutside)
    }
  }, [ref])
}

export default useClickOutside
