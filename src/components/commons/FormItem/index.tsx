import { PropsWithChildren, useId } from 'react'
import { FormItemContext } from './context'
import { mc } from '@/utils/functions/commons'

type FormItemProps = {
  label?: string
  error?: string
  status?: string
  // The item holds several controls and no single input, such as a row of
  // colours. The label then names the group instead of one input.
  group?: boolean
  // Keeps a message that can hold a long name on its one line.
  truncateMessage?: boolean
} & PropsWithChildren

const LABEL_CLASS = 'text-app-default mb-[6px] font-semibold'

const FormItem = ({
  label = '',
  error = '',
  status = '',
  group = false,
  truncateMessage = false,
  children,
}: FormItemProps) => {
  const id = useId()
  const labelId = `${id}-label`
  const messageId = `${id}-msg`
  const message = error || status
  const isStatus = !error && !!status

  const field = {
    id,
    label,
    labelId,
    describedBy: message ? messageId : undefined,
    invalid: !!error,
  }

  return (
    <FormItemContext value={field}>
      <div
        className='flex flex-col'
        role={group ? 'group' : undefined}
        aria-labelledby={group && label ? labelId : undefined}
      >
        {label &&
          (group ? (
            <span id={labelId} className={LABEL_CLASS}>
              {label}
            </span>
          ) : (
            <label id={labelId} htmlFor={id} className={LABEL_CLASS}>
              {label}
            </label>
          ))}

        {children}

        <p
          id={messageId}
          role={error ? 'alert' : isStatus ? 'status' : undefined}
          className={mc(
            'mt-[6px] h-[16px] text-xs',
            truncateMessage && 'truncate',
            isStatus ? 'text-green-700' : 'text-app-danger'
          )}
        >
          {message}
        </p>
      </div>
    </FormItemContext>
  )
}

export default FormItem
