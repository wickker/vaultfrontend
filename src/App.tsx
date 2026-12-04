import { useEffect, useRef, useState } from 'react'
import { ClerkProvider } from '@clerk/clerk-react'
import {
  MutationCache,
  QueryCache,
  QueryClient,
  QueryClientProvider,
} from '@tanstack/react-query'
import axios, { AxiosError } from 'axios'
import {
  BrowserRouter,
  Routes,
  Route,
  useLocation,
  Location,
} from 'react-router'
import { registerSW } from 'virtual:pwa-register'
import { AppError, AppLocation } from './@types/commons'
import Camera from './components/Camera'
import Categories from './components/Categories'
import CategoryModal from './components/Categories/CatgeoryModal'
import { AuthRequired, Toast } from './components/commons'
import Fallback from './components/Fallback'
import Item from './components/Item'
import RecordModal from './components/Item/RecordModal'
import Migration from './components/Keys/Migration'
import Recover from './components/Keys/Recover'
import Setup from './components/Keys/Setup'
import Unlock from './components/Keys/Unlock'
import Main from './components/Main'
import ItemModal from './components/Main/Dashboard/ItemModal'
import Profile from './components/Profile'
import Config from './configs'
import { useToastContext } from './contexts/useToastContext/context'
import VaultKeyProvider from './contexts/useVaultKeyContext'
import { Route as AppRoute, RelativeRoute } from './utils/constants/enums'

const AppRoutes = () => {
  const location: Location<AppLocation> = useLocation()
  const previousLocation = location.state?.previousLocation
  const {
    DASHBOARD,
    ITEMS,
    PROFILE,
    CATEGORIES,
    CAMERA,
    MIGRATE,
    RECOVER,
    SETUP,
    UNLOCK,
  } = AppRoute

  return (
    <>
      <Routes location={previousLocation || location}>
        <Route path={DASHBOARD} element={<Main />} />
        <Route path={CAMERA} element={<Camera />} />
        <Route path={SETUP} element={<Setup />} />
        <Route path={UNLOCK} element={<Unlock />} />
        <Route path={RECOVER} element={<Recover />} />
        <Route path='*' element={<Fallback />} />

        <Route element={<AuthRequired />}>
          <Route path={`${ITEMS}/:id`} element={<Item />} />
          <Route path={PROFILE} element={<Profile />} />
          <Route path={CATEGORIES} element={<Categories />} />
          <Route path={MIGRATE} element={<Migration />} />
        </Route>
      </Routes>

      {previousLocation && (
        <Routes>
          <Route element={<AuthRequired />}>
            <Route
              path={`${DASHBOARD}${RelativeRoute.MODAL}`}
              element={<ItemModal />}
            />
            <Route
              path={`${ITEMS}/:id/${RelativeRoute.MODAL}`}
              element={<RecordModal />}
            />
            <Route
              path={`${CATEGORIES}/${RelativeRoute.MODAL}`}
              element={<CategoryModal />}
            />
          </Route>
        </Routes>
      )}
    </>
  )
}

const App = () => {
  registerSW({ immediate: true })
  const { toast } = useToastContext()
  const toastRef = useRef(toast)
  useEffect(() => {
    toastRef.current = toast
  }, [toast])

  const [client] = useState(() => {
    const handleError = (err: AxiosError<AppError> | Error) => {
      if ('response' in err) {
        toastRef.current.error(
          err.response?.data?.message || JSON.stringify(err)
        )
        return
      }
      toastRef.current.error(err.message || JSON.stringify(err))
    }

    return new QueryClient({
      defaultOptions: {
        queries: {
          refetchOnWindowFocus: false,
        },
      },
      queryCache: new QueryCache({
        onError: handleError,
      }),
      mutationCache: new MutationCache({
        onError: (err, _variables, _context, mutation) => {
          const status = axios.isAxiosError(err)
            ? err.response?.status
            : undefined
          if (status && mutation.meta?.silentStatuses?.includes(status)) return
          handleError(err)
        },
      }),
    })
  })

  return (
    <div className='font-noto-sans'>
      <QueryClientProvider client={client}>
        <BrowserRouter>
          <ClerkProvider
            publishableKey={Config.VITE_CLERK_PUBLISHABLE_KEY}
            afterSignOutUrl={AppRoute.DASHBOARD}
          >
            <VaultKeyProvider>
              <AppRoutes />
            </VaultKeyProvider>
          </ClerkProvider>
        </BrowserRouter>
      </QueryClientProvider>

      <Toast />
    </div>
  )
}

export default App
