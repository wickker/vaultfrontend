import { createContext, useContext } from 'react'
import { ToastPayload } from '@/components/commons/Toast/types'

export type ToastContextMethods = {
  error: (m: string) => void
  warn: (m: string) => void
  success: (m: string) => void
  info: (m: string) => void
  close: (id: string) => void
}

export const ToastContext = createContext<ToastContextMethods>({
  error: () => {},
  warn: () => {},
  success: () => {},
  info: () => {},
  close: () => {},
})

export const ToastsContext = createContext<Array<ToastPayload>>([])

export const useToastContext = () => ({ toast: useContext(ToastContext) })

export const useToasts = () => useContext(ToastsContext)
