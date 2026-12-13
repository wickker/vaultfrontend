import { z } from 'zod'
import { CLIENT_ENC_VERSION, EncVersionSchema } from './enc'
import { ItemSchema, WireItemSchema } from './items'
import { RecordType } from '@/utils/constants/enums'

export const RecordTypeSchema = z.nativeEnum(RecordType)

// Requests
export const RecordFormSchema = z.object({
  name: RecordTypeSchema,
  value: z.string().trim().min(1),
})

export const CreateRecordRequestSchema = RecordFormSchema.merge(
  z.object({
    item_id: z.number(),
  })
)

export const UpdateRecordRequestSchema = RecordFormSchema.merge(
  z.object({
    id: z.number(),
  })
)

// Responses
export const WireRecordSchema = z.object({
  id: z.number(),
  name: z.string(),
  value: z.string(),
  enc_version: EncVersionSchema,
})

// The name and value are sealed on the wire, so the type is only known after
// `openRecord` decrypts them. A record that doesn't decrypt has neither.
export const RecordSchema = z.discriminatedUnion('unreadable', [
  z.object({
    id: z.number(),
    name: RecordTypeSchema,
    value: z.string(),
    unreadable: z.literal(false),
  }),
  z.object({ id: z.number(), unreadable: z.literal(true) }),
])

// GET /records answers with the item's id, name and version only, not its
// category_id or created_at.
export const WireRecordsByItemSchema = WireItemSchema.pick({
  id: true,
  name: true,
  enc_version: true,
}).merge(z.object({ records: z.array(WireRecordSchema) }))

export const GetRecordsByItemResponseSchema = ItemSchema.pick({
  id: true,
  name: true,
  unreadable: true,
}).merge(
  z.object({
    records: z.array(RecordSchema),
  })
)

export type CreateRecordRequest = z.infer<typeof CreateRecordRequestSchema>
export type GetRecordsByItemResponse = z.infer<
  typeof GetRecordsByItemResponseSchema
>
export type Record = z.infer<typeof RecordSchema>
export type UpdateRecordRequest = z.infer<typeof UpdateRecordRequestSchema>
export type WireRecord = z.infer<typeof WireRecordSchema>
export type WireRecordsByItem = z.infer<typeof WireRecordsByItemSchema>
export type WireRecordRequest = {
  name: string
  value: string
  enc_version: typeof CLIENT_ENC_VERSION
}
export type WireCreateRecordRequest = WireRecordRequest & { item_id: number }
