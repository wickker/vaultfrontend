import { useAuth } from '@clerk/react'
import { Navigate, Outlet } from 'react-router'
import KeysRequired from '@/components/commons/KeysRequired'
import { Route } from '@/utils/constants/enums'

const AuthRequired = () => {
  const { isLoaded, isSignedIn } = useAuth()

  if (isLoaded && !isSignedIn) {
    return <Navigate to={Route.DASHBOARD} replace />
  }

  return (
    <KeysRequired>
      <Outlet />
    </KeysRequired>
  )
}

export default AuthRequired
