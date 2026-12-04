import { PropsWithChildren } from 'react'
import { mc } from '@/utils/functions/commons'

type FormItemProps = {
  label?: string
  htmlFor?: string
  error?: string
  status?: string
} & PropsWithChildren

const FormItem = ({
  label = '',
  htmlFor,
  error = '',
  status = '',
  children,
}: FormItemProps) => {
  const isStatus = !error && !!status

  return (
    <div className='flex flex-col'>
      {label && (
        <label
          htmlFor={htmlFor}
          className='text-app-default mb-[6px] font-semibold'
        >
          {label}
        </label>
      )}

      {children}

      <p
        id={htmlFor && `${htmlFor}-msg`}
        role={error ? 'alert' : isStatus ? 'status' : undefined}
        className={mc(
          'mt-[6px] h-[16px] text-xs',
          isStatus ? 'text-green-700' : 'text-app-danger'
        )}
      >
        {error || status}
      </p>
    </div>
  )
}

export default FormItem
