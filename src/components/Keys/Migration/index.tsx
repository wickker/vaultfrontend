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
  const startedRef = useRef(false)

  useEffect(() => {
    scopeRef.current = scope
  }, [scope])

  const statusTotal = status.data?.total
  const refetchStatus = status.refetch

  useEffect(() => {
    if (!statusTotal || startedRef.current || !scope) return
    startedRef.current = true
    setTotal(statusTotal)
    runMigration({
      api: migrationApi,
      getScope: () => scopeRef.current,
      onProgress: setSummary,
    })
      .then(async (result) => {
        setSummary(result)
        if (result.locked) return
        const { data } = await refetchStatus()
        const leftover = Math.max(0, (data?.total ?? 0) - result.skipped.length)
        if (!result.skipped.length && !result.halted && !data?.total) {
          toast.success('Encryption upgraded.')
          navigate(next, { replace: true })
          return
        }
        setPhase({ name: 'done', leftover })
      })
      .catch(() => setPhase({ name: 'failed' }))
  }, [statusTotal, scope, migrationApi, refetchStatus, toast, navigate, next])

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
  const now = summary.upgraded + summary.current
  const skippedCount = summary.skipped.length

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
                The upgrade stopped early so nothing else was changed. The rows
                not listed as upgraded still work, and Vault tries them again
                the next time you unlock.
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
                  {summary.skipped.map((row) => (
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
                could not be read this time. Vault tries again the next time you
                unlock.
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
