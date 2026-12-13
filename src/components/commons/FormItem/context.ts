import { createContext, useContext } from 'react'

// What a FormItem tells the control inside it, so the label, the control and
// the message under it are linked without each screen wiring ids by hand.
export type FormItemField = {
  id: string
  label: string
  labelId: string
  // Set only while the message slot holds text.
  describedBy?: string
  invalid: boolean
}

export const FormItemContext = createContext<FormItemField | undefined>(
  undefined
)

export const useFormItem = () => useContext(FormItemContext)
