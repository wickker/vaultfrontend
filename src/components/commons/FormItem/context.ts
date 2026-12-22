import { createContext, useContext } from 'react'

export type FormItemField = {
  id: string
  label: string
  labelId: string
  describedBy?: string
  invalid: boolean
}

export const FormItemContext = createContext<FormItemField | undefined>(
  undefined
)

export const useFormItem = () => useContext(FormItemContext)
