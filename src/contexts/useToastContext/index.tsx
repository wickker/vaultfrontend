import { PropsWithChildren, useMemo, useState } from 'react'
import { nanoid } from 'nanoid'
import { ToastContext, ToastContextMethods, ToastsContext } from './context'
import { Toast, ToastPayload } from '@/components/commons/Toast/types'

const ToastProvider = ({ children }: PropsWithChildren) => {
  const [toasts, setToasts] = useState<Array<ToastPayload>>([])

  const toast = useMemo<ToastContextMethods>(() => {
    const remove = (id: string) =>
      setToasts((prev) => prev.filter((t) => t.id !== id))

    const add = (type: Toast) => (message: string) => {
      const id = nanoid()
      setToasts((prev) => [...prev, { message, id, type }])
      setTimeout(() => remove(id), 5000)
    }

    return {
      error: add(Toast.ERROR),
      warn: add(Toast.WARNING),
      success: add(Toast.SUCCESS),
      info: add(Toast.INFO),
      close: remove,
    }
  }, [])

  return (
    <ToastContext.Provider value={toast}>
      <ToastsContext.Provider value={toasts}>{children}</ToastsContext.Provider>
    </ToastContext.Provider>
  )
}

export default ToastProvider
