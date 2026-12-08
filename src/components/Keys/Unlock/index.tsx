import { FormEvent, useState } from 'react'
import { useAuth, useClerk, useUser } from '@clerk/clerk-react'
import { RiLoader4Line, RiLogoutBoxRLine } from 'react-icons/ri'
import {
  Location,
  Navigate,
  useLocation,
  useNavigate,
  useSearchParams,
} from 'react-router'
import { recoverPath, safeNext } from './next'
import { AppLocation } from '@/@types/commons'
import { Button, FormItem, Input, KeysLoadFailed } from '@/components/commons'
import { ButtonVariant } from '@/components/commons/Button/types'
import { useToastContext } from '@/contexts/useToastContext/context'
import { AUTO_LOCK_SECONDS } from '@/contexts/useVaultKeyContext/config'
import { useVaultKeyContext } from '@/contexts/useVaultKeyContext/context'
import { describeIdle } from '@/contexts/useVaultKeyContext/idle'
import { VaultCryptoError, unwrapWithPassword } from '@/crypto'
import useKeys from '@/hooks/queries/useKeys'
import { Route } from '@/utils/constants/enums'

const Spinner = () => (
  <div className='bg-app-background flex h-[100dvh] w-full items-center justify-center'>
    <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
  </div>
)

const Unlock = () => {
  const { isLoaded, isSignedIn } = useAuth()
  const { user } = useUser()
  const { signOut } = useClerk()
  const { toast } = useToastContext()
  const { vaultKey, lockedByIdle, unlock } = useVaultKeyContext()
  const { useGetKeysQuery, useSetVerifierMutation } = useKeys()
  const keys = useGetKeysQuery()
  const setVerifier = useSetVerifierMutation()
  const navigate = useNavigate()
  const location: Location<AppLocation | undefined> = useLocation()
  const [params] = useSearchParams()
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string>()
  const [isBusy, setIsBusy] = useState(false)

  const next = safeNext(params.get('next'))

  if (isLoaded && !isSignedIn) return <Navigate to={Route.DASHBOARD} replace />
  if (keys.isError) return <KeysLoadFailed onRetry={() => keys.refetch()} />
  if (!keys.isSuccess) return <Spinner />
  if (keys.data === null) return <Navigate to={Route.SETUP} replace />
  if (vaultKey) return <Navigate to={next} replace />

  const bundle = keys.data

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    if (!password || isBusy) return
    setIsBusy(true)
    setError(undefined)
    try {
      const { vaultKey: unlocked, verifier } = await unwrapWithPassword(
        bundle,
        password
      )
      if (!bundle.has_verifier) setVerifier.mutate({ verifier })
      unlock(unlocked)
    } catch (err) {
      if (err instanceof VaultCryptoError && err.code === 'wrong-key') {
        setError('Wrong master password.')
      } else {
        toast.error(
          "Couldn't unlock your vault. Reload the page and try again."
        )
      }
      setIsBusy(false)
    }
  }

  return (
    <div className='bg-app-background flex min-h-[100dvh] w-full justify-center'>
      <div className='flex min-h-[100dvh] w-full max-w-md flex-col gap-y-4 px-6 py-4'>
        <div className='mt-12 flex flex-col items-center gap-y-3'>
          <svg viewBox='0 0 24 24' width='40' height='40' aria-hidden='true'>
            <rect x='5' y='10.5' width='14' height='10' rx='2' fill='#0f172a' />
            <path
              d='M8 10.5V7.5a4 4 0 0 1 8 0v3'
              fill='none'
              stroke='#0f172a'
              strokeWidth='2'
            />
          </svg>
          <h1 className='text-app-default text-2xl font-semibold'>
            {lockedByIdle ? 'Vault locked' : 'Unlock your vault'}
          </h1>
          <p className='text-sm text-slate-500'>
            {user?.primaryEmailAddress?.emailAddress}
          </p>
        </div>

        {lockedByIdle && (
          <p
            role='status'
            className='text-app-default rounded-md bg-slate-200 p-3 text-sm'
          >
            Locked after {describeIdle(AUTO_LOCK_SECONDS)} without activity.
            You&apos;re still signed in.
          </p>
        )}
        {!lockedByIdle && location.state?.notice === 'keys-exist' && (
          <p
            role='status'
            className='text-app-default rounded-md bg-slate-200 p-3 text-sm'
          >
            This account already has a vault, probably set up in another tab.
            Enter the master password you chose there. The one you just typed
            wasn&apos;t saved.
          </p>
        )}

        <form onSubmit={handleSubmit} className='flex flex-col'>
          <FormItem
            label='Master password'
            htmlFor='unlock-master-password'
            error={error}
          >
            <Input
              id='unlock-master-password'
              type='password'
              autoComplete='current-password'
              placeholder='Enter your master password'
              value={password}
              onChange={(e) => {
                setPassword(e.target.value)
                setError(undefined)
              }}
            />
          </FormItem>
          <Button
            type='submit'
            className='mt-4 w-full'
            disabled={!password || isBusy}
            isLoading={isBusy}
          >
            Unlock
          </Button>
        </form>

        <Button
          type='button'
          variant={ButtonVariant.LINK}
          className='self-center'
          onClick={() => navigate(recoverPath(next))}
        >
          Forgot master password?
        </Button>
        <div className='grow' />
        <Button
          type='button'
          variant={ButtonVariant.LINK}
          className='self-center text-slate-500'
          onClick={() => signOut()}
          icon={<RiLogoutBoxRLine className='h-5 w-5' />}
        >
          Sign out
        </Button>
      </div>
    </div>
  )
}

export default Unlock
