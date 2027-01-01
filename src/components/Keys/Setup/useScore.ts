import { useEffect, useState } from 'react'
import { Score, loadScorer } from './strength'

export const useScore = (password: string): Score => {
  const [scorer, setScorer] = useState<(password: string) => Score>()

  useEffect(() => {
    void loadScorer().then((fn) => setScorer(() => fn))
  }, [])

  return scorer && password ? scorer(password) : 0
}
