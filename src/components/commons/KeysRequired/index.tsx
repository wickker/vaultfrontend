import { PropsWithChildren } from 'react'
import { RiLoader4Line } from 'react-icons/ri'
import { Navigate } from 'react-router'
import useKeys from '@/hooks/queries/useKeys'
import { Route } from '@/utils/constants/enums'

const KeysRequired = ({ children }: PropsWithChildren) => {
  const { useGetKeysQuery } = useKeys()
  const keys = useGetKeysQuery()

  if (keys.isSuccess && keys.data === null) {
    return <Navigate to={Route.SETUP} replace />
  }

  if (!keys.isSuccess) {
    return (
      <div className='flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  return children
}

export default KeysRequired
