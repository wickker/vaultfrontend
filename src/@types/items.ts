import { z } from 'zod'
import { CLIENT_ENC_VERSION, EncVersionSchema } from './enc'
import { GetItemsOrderBy } from '@/utils/constants/enums'

// Requests
export const ItemFormSchema = z.object({
  name: z.string().trim().min(1),
  category_id: z.number(),
})

export const UpdateItemRequestSchema = z
  .object({
    id: z.number(),
  })
  .merge(ItemFormSchema)

export const GetItemsRequestSchema = z.object({
  search_phrase: z.string().optional(),
  order_by: z.nativeEnum(GetItemsOrderBy),
  category_id: z.number().optional(),
})

// Responses
export const WireItemSchema = z
  .object({
    created_at: z.string(),
    enc_version: EncVersionSchema,
  })
  .merge(UpdateItemRequestSchema)

export const ItemSchema = WireItemSchema.omit({ enc_version: true }).merge(
  z.object({ unreadable: z.boolean() })
)

export type CreateItemRequest = z.infer<typeof ItemFormSchema>
export type GetItemsRequest = z.infer<typeof GetItemsRequestSchema>
export type Item = z.infer<typeof ItemSchema>
export type UpdateItemRequest = z.infer<typeof UpdateItemRequestSchema>
export type WireItem = z.infer<typeof WireItemSchema>
export type WireItemRequest = CreateItemRequest & {
  enc_version: typeof CLIENT_ENC_VERSION
}
