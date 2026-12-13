import { UIEvent, useState } from 'react'

const useScrollToBottom = () => {
  const [isBottom, setIsBottom] = useState(false)

  // Zoomed pages scroll in fractions of a pixel, so the bottom is within 1 px.
  const handleScrollToBottom = (e: UIEvent<HTMLDivElement>) => {
    const { scrollHeight, scrollTop, clientHeight } = e.currentTarget
    setIsBottom(Math.abs(scrollHeight - scrollTop - clientHeight) <= 1)
  }

  return { handleScrollToBottom, isBottom }
}

export default useScrollToBottom
