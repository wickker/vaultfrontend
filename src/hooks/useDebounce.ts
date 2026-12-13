import { useEffect } from 'react'
import useLatest from './useLatest'

const useDebounce = (
  currentValue: string,
  handleDebouncedValue: (v: string) => void,
  delay: number = 1000
) => {
  const latestHandler = useLatest(handleDebouncedValue)

  useEffect(() => {
    const timeoutId = setTimeout(
      () => latestHandler.current(currentValue),
      delay
    )

    return () => {
      clearTimeout(timeoutId)
    }
  }, [currentValue, delay, latestHandler])
}

export default useDebounce
