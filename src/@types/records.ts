import { z } from 'zod'
import { CLIENT_ENC_VERSION, EncVersionSchema } from './enc'
import { ItemSchema, WireItemSchema } from './items'

// Requests
export const RecordFormSchema = z.object({
  name: z.string().trim().min(1),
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

export const RecordSchema = WireRecordSchema.omit({ enc_version: true }).merge(
  z.object({ unreadable: z.boolean() })
)

export const WireRecordsByItemSchema = WireItemSchema.merge(
  z.object({ records: z.array(WireRecordSchema) })
)

export const GetRecordsByItemResponseSchema = ItemSchema.merge(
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
export type WireRecordRequest = z.infer<typeof RecordFormSchema> & {
  enc_version: typeof CLIENT_ENC_VERSION
}
export type WireCreateRecordRequest = WireRecordRequest & { item_id: number }
