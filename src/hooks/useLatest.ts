import { useEffect, useRef } from 'react'

// A ref that always holds the value from the latest render, so an effect can
// call the latest callback without listing it as a dependency.
const useLatest = <T>(value: T) => {
  const ref = useRef(value)
  useEffect(() => {
    ref.current = value
  })
  return ref
}

export default useLatest
