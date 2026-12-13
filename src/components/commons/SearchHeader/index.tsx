import { ChangeEvent, useEffect, useRef, useState } from 'react'
import { AnimatePresence, motion } from 'motion/react'
import { RxCross2 } from 'react-icons/rx'
import { TbSearch } from 'react-icons/tb'
import { IconButton, Input } from '@/components/commons'
import useDebounce from '@/hooks/useDebounce'

type SearchHeaderProps = {
  onSearchChange: (s: string) => void
  isSearchDisabled?: boolean
}

const SearchHeader = ({
  onSearchChange = () => {},
  isSearchDisabled = false,
}: SearchHeaderProps) => {
  const [isSearchVisible, setIsSearchVisible] = useState(false)
  const [searchValue, setSearchValue] = useState('')
  const inputRef = useRef<HTMLInputElement>(null)
  useDebounce(searchValue, onSearchChange)

  const showSearch = () => setIsSearchVisible(true)

  const hideSearch = () => {
    setIsSearchVisible(false)
    setSearchValue('')
  }

  const handleSearch = (e: ChangeEvent<HTMLInputElement>) =>
    setSearchValue(e.target.value)

  useEffect(() => {
    if (isSearchVisible && inputRef.current) {
      inputRef.current.focus()
    }
  }, [isSearchVisible])

  return (
    <AnimatePresence>
      {isSearchVisible ? (
        <motion.div
          className='text-app-default bg-app-background flex h-[92px] items-center justify-between gap-x-3 p-6'
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.25 }}
        >
          <Input
            aria-label='Search items'
            value={searchValue}
            onChange={handleSearch}
            ref={inputRef}
          />

          <IconButton label='Close search' onClick={hideSearch}>
            <RxCross2 className='h-10 w-10' />
          </IconButton>
        </motion.div>
      ) : (
        <motion.div
          className='text-app-default bg-app-background flex h-[92px] items-center justify-between gap-x-3 p-6'
          exit={{ opacity: 0 }}
          transition={{ duration: 0.25 }}
        >
          <h1 className='text-3xl font-semibold'>Vault</h1>

          <IconButton
            label='Search'
            onClick={showSearch}
            disabled={isSearchDisabled}
          >
            <TbSearch className='h-8 w-8' />
          </IconButton>
        </motion.div>
      )}
    </AnimatePresence>
  )
}

export default SearchHeader
