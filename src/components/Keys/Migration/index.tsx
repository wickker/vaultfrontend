import { useEffect, useRef, useState } from 'react'
import { RiLoader4Line } from 'react-icons/ri'
import { Navigate, useNavigate, useSearchParams } from 'react-router'
import { safeNext } from '../Unlock/next'
import { Button } from '@/components/commons'
import { useToastContext } from '@/contexts/useToastContext/context'
import useMigration from '@/hooks/queries/useMigration'
import useScope from '@/hooks/useScope'
import { MigrationSummary, runMigration } from '@/utils/functions/migration'

type Phase =
  | { name: 'running' }
  | { name: 'done'; leftover: number }
  | { name: 'failed' }

const EMPTY: MigrationSummary = {
  upgraded: 0,
  current: 0,
  gone: 0,
  skipped: [],
  halted: false,
  locked: false,
}

const Migration = () => {
  const { migrationApi, useMigrationHandled, useMigrationStatusQuery } =
    useMigration()
  const status = useMigrationStatusQuery()
  const { markHandled } = useMigrationHandled()
  const { scope } = useScope()
  const { toast } = useToastContext()
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const next = safeNext(params.get('next'))
  const [phase, setPhase] = useState<Phase>({ name: 'running' })
  const [summary, setSummary] = useState(EMPTY)
  const [total, setTotal] = useState<number>()
  const scopeRef = useRef(scope)
  const finishedRef = useRef(false)
  const [startTotal, setStartTotal] = useState<number>()
  const vaultKey = scope?.key
  const userId = scope?.userId

  const latest = useRef({
    migrationApi,
    refetchStatus: status.refetch,
    toast,
    navigate,
    next,
  })

  useEffect(() => {
    scopeRef.current = scope
    latest.current = {
      migrationApi,
      refetchStatus: status.refetch,
      toast,
      navigate,
      next,
    }
  })

  const statusTotal = status.data?.total

  useEffect(() => {
    if (statusTotal) setStartTotal((first) => first ?? statusTotal)
  }, [statusTotal])

  useEffect(() => {
    if (!startTotal || finishedRef.current || !vaultKey || !userId) return
    const controller = new AbortController()
    const { signal } = controller
    setTotal(startTotal)
    runMigration({
      api: latest.current.migrationApi,
      getScope: () => scopeRef.current,
      signal,
      onProgress: (progress) => {
        if (!signal.aborted) setSummary(progress)
      },
    })
      .then(async (result) => {
        if (signal.aborted || result.locked) return
        finishedRef.current = true
        setSummary(result)
        const { refetchStatus, toast, navigate, next } = latest.current
        const { data } = await refetchStatus()
        const unmatched = result.skipped.filter((r) => r.reason !== 'readback')
        const leftover = Math.max(0, (data?.total ?? 0) - unmatched.length)
        if (!result.skipped.length && !result.halted && !data?.total) {
          toast.success('Encryption upgraded.')
          navigate(next, { replace: true })
          return
        }
        setPhase({ name: 'done', leftover })
      })
      .catch(() => {
        if (!signal.aborted) setPhase({ name: 'failed' })
      })
    return () => controller.abort()
  }, [startTotal, vaultKey, userId])

  if (
    status.isError ||
    (status.isSuccess && statusTotal === 0 && total === undefined)
  ) {
    return <Navigate to={next} replace />
  }

  if (total === undefined) {
    return (
      <div className='flex h-[100dvh] w-full items-center justify-center'>
        <RiLoader4Line className='text-app-default h-8 w-8 animate-spin' />
      </div>
    )
  }

  const max = Math.max(0, total - summary.gone)
  const unconfirmed = summary.skipped.filter((r) => r.reason === 'readback')
  const unmatched = summary.skipped.filter((r) => r.reason !== 'readback')
  const now = summary.upgraded + summary.current + unconfirmed.length
  const skippedCount = unmatched.length

  const goToVault = () => {
    markHandled()
    navigate(next, { replace: true })
  }

  return (
    <div className='bg-app-background flex min-h-[100dvh] w-full justify-center'>
      <div className='flex min-h-[100dvh] w-full max-w-md flex-col gap-y-4 px-6 py-4'>
        {phase.name === 'running' ? (
          <>
            <h1 className='text-app-default mt-12 text-2xl font-semibold'>
              Upgrading your encryption
            </h1>
            <p className='text-sm text-slate-500'>
              Your existing items are being re-encrypted on this device, so the
              server can no longer read them.
            </p>
            <div
              role='progressbar'
              aria-label='Records upgraded'
              aria-valuemin={0}
              aria-valuenow={now}
              aria-valuemax={max}
              className='h-2 w-full overflow-hidden rounded-full bg-slate-200'
            >
              <div
                className='bg-app-default h-full transition-all'
                style={{ width: `${max ? (now / max) * 100 : 0}%` }}
              />
            </div>
            <p className='text-app-default font-semibold'>
              {now} of {max} records
            </p>
            <p
              role='status'
              className='text-app-default rounded-md bg-slate-200 p-3 text-sm'
            >
              You can close this tab. It picks up where it stopped the next time
              you unlock.
            </p>
            <div className='grow' />
            <Button type='button' className='w-full' disabled isLoading>
              Working…
            </Button>
          </>
        ) : (
          <>
            <h1 className='text-app-default mt-12 text-2xl font-semibold'>
              Upgrade finished
            </h1>
            <p
              role='status'
              className='text-app-default rounded-md bg-slate-200 p-3 text-sm font-semibold'
            >
              {now} of {max} records upgraded.
            </p>
            {(phase.name === 'failed' || summary.halted) && (
              <p role='alert' className='text-app-danger text-sm'>
                The upgrade stopped early, so no other rows were changed. They
                still work, and Vault tries them again the next time you unlock.
              </p>
            )}
            {skippedCount > 0 && (
              <>
                <p className='text-sm text-slate-500'>
                  {skippedCount === 1
                    ? "This one didn't match"
                    : `These ${skippedCount} didn't match`}{' '}
                  after re-encrypting, so{' '}
                  {skippedCount === 1 ? 'it was' : 'they were'} left as{' '}
                  {skippedCount === 1 ? 'it was' : 'they were'}. They still
                  work. Vault tries them again the next time you unlock.
                </p>
                <ul
                  data-testid='skipped-rows'
                  className='text-app-default list-none rounded-md bg-white p-3 text-sm'
                >
                  {unmatched.map((row) => (
                    <li key={`${row.table}-${row.id}`}>{row.label}</li>
                  ))}
                </ul>
              </>
            )}
            {unconfirmed.length > 0 && (
              <>
                <p className='text-sm text-slate-500'>
                  Vault saved{' '}
                  {unconfirmed.length === 1
                    ? 'this one'
                    : `these ${unconfirmed.length}`}{' '}
                  but could not confirm{' '}
                  {unconfirmed.length === 1 ? 'it' : 'them'} afterwards, so it
                  stopped here. Vault checks{' '}
                  {unconfirmed.length === 1 ? 'it' : 'them'} again the next time
                  you unlock.
                </p>
                <ul
                  data-testid='unconfirmed-rows'
                  className='text-app-default list-none rounded-md bg-white p-3 text-sm'
                >
                  {unconfirmed.map((row) => (
                    <li key={`${row.table}-${row.id}`}>{row.label}</li>
                  ))}
                </ul>
              </>
            )}
            {phase.name === 'done' && phase.leftover > 0 && (
              <p className='text-sm text-slate-500'>
                {phase.leftover === 1
                  ? '1 more row'
                  : `${phase.leftover} more rows`}{' '}
                {summary.halted
                  ? 'were not tried because the upgrade stopped.'
                  : 'could not be read this time.'}{' '}
                Vault tries again the next time you unlock.
              </p>
            )}
            <div className='grow' />
            <Button type='button' className='w-full' onClick={goToVault}>
              Go to my vault
            </Button>
          </>
        )}
      </div>
    </div>
  )
}

export default Migration
