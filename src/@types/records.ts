import { z } from 'zod'
import { CLIENT_ENC_VERSION, EncVersionSchema } from './enc'
import { ItemSchema, WireItemSchema } from './items'
import {
  OwnRecordTypeSchema,
  RecordTypeRefSchema,
  RecordTypeSchema,
  WireRecordTypeSchema,
} from './recordTypes'

export const RecordFormSchema = z.object({
  type: RecordTypeRefSchema,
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

export const WireRecordSchema = z.object({
  id: z.number(),
  name: z.string(),
  value: z.string(),
  enc_version: EncVersionSchema,
  record_type: WireRecordTypeSchema.nullable(),
})

export const RecordSchema = z.discriminatedUnion('unreadable', [
  z.object({
    id: z.number(),
    type: RecordTypeSchema,
    value: z.string(),
    unreadable: z.literal(false),
  }),
  z.object({
    id: z.number(),
    // Your type is sealed apart from the record, so it can outlive it.
    type: OwnRecordTypeSchema.optional(),
    unreadable: z.literal(true),
  }),
])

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
  record_type_id: number | null
}
export type WireCreateRecordRequest = WireRecordRequest & { item_id: number }
