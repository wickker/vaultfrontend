import { useEffect } from 'react'
import { useEnsureDefaultCategory } from '@/hooks/queries/useCategory'

const EnsureDefaultCategory = () => {
  const { mutate } = useEnsureDefaultCategory()

  useEffect(() => {
    mutate()
  }, [mutate])

  return null
}

export default EnsureDefaultCategory
