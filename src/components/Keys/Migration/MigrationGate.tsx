import { PropsWithChildren } from 'react'
import { RiLoader4Line } from 'react-icons/ri'
import { Location, Navigate, useLocation } from 'react-router'
import { AppLocation } from '@/@types/commons'
import { migratePath } from '@/components/Keys/Unlock/next'
import useMigration from '@/hooks/queries/useMigration'
import { Route } from '@/utils/constants/enums'

const MigrationGate = ({ children }: PropsWithChildren) => {
  const { useMigrationHandled, useMigrationStatusQuery } = useMigration()
  const status = useMigrationStatusQuery()
  const { handled } = useMigrationHandled()
  const location: Location<AppLocation | undefined> = useLocation()

  if (location.pathname === Route.MIGRATE) return children

  if (status.isPending) {
    return (
      <div className='bg-app-background flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  if (!handled && status.data && status.data.total > 0) {
    const { pathname, search, hash } =
      location.state?.previousLocation ?? location
    return <Navigate to={migratePath(`${pathname}${search}${hash}`)} replace />
  }

  return children
}

export default MigrationGate
