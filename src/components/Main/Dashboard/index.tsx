import { useMemo, useState } from 'react'
import { FaPlus } from 'react-icons/fa6'
import { RiLoader4Line } from 'react-icons/ri'
import { useLocation, useNavigate } from 'react-router'
import Chips from './Chips'
import { ItemModalProps } from './ItemModal'
import ItemTile from './ItemTile'
import { Category } from '@/@types/categories'
import { AppLocation } from '@/@types/commons'
import { Item } from '@/@types/items'
import { Button, NoItemsYet, Page, SearchHeader } from '@/components/commons'
import useCategory from '@/hooks/queries/useCategory'
import useItem from '@/hooks/queries/useItem'
import useScrollToBottom from '@/hooks/useScrollToBottom'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { GetItemsOrderBy, RelativeRoute } from '@/utils/constants/enums'
import { mc } from '@/utils/functions/commons'
import { DEFAULT_CATEGORY } from '@/utils/functions/defaultCategory'
import { viewItems } from '@/utils/functions/items'

const Dashboard = () => {
  // state
  const [searchPhrase, setSearchPhrase] = useState<string>()
  const [orderBy, setOrderBy] = useState<GetItemsOrderBy>(
    GetItemsOrderBy.NAME_ASC
  )
  const [categoryId, setCategoryId] = useState(0)

  // hooks
  const navigate = useNavigate()
  const location = useLocation()
  const { isBottom, handleScrollToBottom } = useScrollToBottom()

  // query
  const { useGetItemsQuery } = useItem()
  const getItems = useGetItemsQuery()
  const { useGetCategoriesQuery } = useCategory()
  const getCategories = useGetCategoriesQuery()
  const isLoading = getItems.isFetching || getCategories.isFetching
  const items = useMemo(
    () =>
      viewItems(getItems.data ?? [], {
        searchPhrase,
        orderBy,
        categoryId: categoryId || undefined,
      }),
    [getItems.data, searchPhrase, orderBy, categoryId]
  )
  const hasItems =
    getItems.isSuccess && getCategories.isSuccess && items.length > 0
  const categories: Array<Category> = useMemo(
    () =>
      (getCategories.data ?? []).map((c) =>
        c.unreadable ? { ...c, name: UNREADABLE_LABEL } : c
      ),
    [getCategories.data]
  )
  const categoryInitialsMap = useMemo(
    () =>
      categories.reduce<Record<number, Category>>((res, c) => {
        res[c.id] = {
          ...c,
          name: c.unreadable ? '?' : getInitials(c.name),
        }
        return res
      }, {}),
    [categories]
  )

  function getInitials(text: string) {
    const str = text.trim().split(' ')
    if (str.length === 0) return ''
    if (str.length === 1) {
      return str[0].charAt(0).toUpperCase()
    }
    return `${str[0].charAt(0)}${str[1].charAt(0)}`.toUpperCase()
  }

  const handleSearchChange = (s: string) => {
    const trimmed = s.trim()
    if (!trimmed) {
      setSearchPhrase(undefined)
      return
    }
    setSearchPhrase(trimmed)
  }

  const handleAddItem = () => {
    const fallback = categories.find((c) => c.name === DEFAULT_CATEGORY.name)
    navigate(RelativeRoute.MODAL, {
      state: {
        props: {
          dashboardCategoryId: categoryId || (fallback ?? categories[0]).id,
          categories,
        },
        previousLocation: location,
      } satisfies AppLocation<ItemModalProps>,
    })
  }

  const handleEditItem = (item: Item) =>
    navigate(RelativeRoute.MODAL, {
      state: {
        props: { item, dashboardCategoryId: 0, categories },
        previousLocation: location,
      } satisfies AppLocation<ItemModalProps>,
    })

  const handleOrderByChange = (v: GetItemsOrderBy) => setOrderBy(v)

  const handleCategoryChange = (v: number) => setCategoryId(v)

  const renderItems = () => {
    if (isLoading)
      return (
        <div className='bg-app-background flex h-full w-full items-center justify-center'>
          <RiLoader4Line className='h-10 w-10 animate-spin text-slate-400' />
        </div>
      )

    if (!hasItems && searchPhrase)
      return (
        <div className='bg-app-background flex h-full w-full items-center justify-center'>
          <p className='text-slate-500'>
            No search results found for {searchPhrase}
          </p>
        </div>
      )

    if (!hasItems) return <NoItemsYet />

    return (
      <div
        className='bg-app-background scrollbar relative flex h-full w-full flex-col gap-y-3 overflow-y-auto px-6 pb-22'
        onScroll={handleScrollToBottom}
      >
        {items.map((item) => (
          <ItemTile
            key={item.id}
            item={item}
            onEdit={() => handleEditItem(item)}
            categoryInitials={categoryInitialsMap[item.category_id]?.name}
            categoryColor={categoryInitialsMap[item.category_id]?.color}
          />
        ))}
      </div>
    )
  }

  return (
    <Page
      header={
        <div className='bg-app-background pb-5'>
          <SearchHeader
            onSearchChange={handleSearchChange}
            isSearchDisabled={isLoading}
          />
          <Chips
            orderBy={orderBy}
            onOrderByChange={handleOrderByChange}
            isDisabled={isLoading}
            categoryId={categoryId}
            onCategoryChange={handleCategoryChange}
            categories={categories}
          />
        </div>
      }
      className='relative'
    >
      {renderItems()}

      <div
        className={mc(
          'absolute right-[28px] bottom-[76px] max-h-[36px] w-full max-w-[36px]',
          isBottom && 'animate-bounce'
        )}
      >
        <Button
          icon={<FaPlus className='h-5 w-5' />}
          className='rounded-full p-2'
          onClick={handleAddItem}
          disabled={isLoading || categories.length === 0}
        />
      </div>
    </Page>
  )
}

export default Dashboard
