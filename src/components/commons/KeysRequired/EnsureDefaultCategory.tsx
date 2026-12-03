import { useEffect } from 'react'
import useCategory from '@/hooks/queries/useCategory'

const EnsureDefaultCategory = () => {
  const { useEnsureDefaultCategoryMutation } = useCategory()
  const { mutate } = useEnsureDefaultCategoryMutation()

  useEffect(() => {
    mutate()
  }, [mutate])

  return null
}

export default EnsureDefaultCategory
