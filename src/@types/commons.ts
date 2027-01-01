import { JSX } from 'react'
import { z } from 'zod'

export const PathSchema = z.object({
  pathname: z.string(),
  search: z.string(),
  hash: z.string(),
})

const CreateSchema = z.object({ kind: z.literal('create') })
const EditSchema = z.object({ kind: z.literal('edit'), id: z.number() })

export const CategoryModalStateSchema = z.discriminatedUnion('kind', [
  CreateSchema,
  EditSchema,
])

export const ItemModalStateSchema = z.discriminatedUnion('kind', [
  CreateSchema.extend({ categoryId: z.number() }),
  EditSchema,
])

export const RecordModalStateSchema = CategoryModalStateSchema

// A modal route's history.state. The browser keeps it after the vault locks
// and across reloads, so it holds ids only. The modal reads its row from the
// query cache, and parses `modal` with its own schema.
export const ModalLocationStateSchema = z.object({
  previousLocation: PathSchema,
  modal: z.unknown(),
})

export const UnlockNoticeSchema = z.object({ notice: z.literal('keys-exist') })

export type Path = z.infer<typeof PathSchema>
export type CategoryModalState = z.infer<typeof CategoryModalStateSchema>
export type ItemModalState = z.infer<typeof ItemModalStateSchema>
export type RecordModalState = z.infer<typeof RecordModalStateSchema>
export type ModalLocationState = z.infer<typeof ModalLocationStateSchema>

export type AppError = {
  message: string
}

export type OptionItem<T = string> = {
  text: JSX.Element | string
  value: T
  // Printed above this option, to start a group.
  heading?: string
  // A row that shows but can't be picked.
  disabled?: boolean
  // Puts the row inside other controls, such as an edit button or a swipe.
  wrap?: (option: JSX.Element) => JSX.Element
}

declare module '@tanstack/react-query' {
  interface Register {
    queryMeta: { silent?: boolean }
    mutationMeta: { silent?: boolean }
  }
}
