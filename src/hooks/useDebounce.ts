import { useEffect, useEffectEvent } from 'react'

const useDebounce = (
  currentValue: string,
  handleDebouncedValue: (v: string) => void,
  delay: number = 1000
) => {
  const onDebounced = useEffectEvent(handleDebouncedValue)

  useEffect(() => {
    const timeoutId = setTimeout(() => onDebounced(currentValue), delay)

    return () => {
      clearTimeout(timeoutId)
    }
  }, [currentValue, delay])
}

export default useDebounce
