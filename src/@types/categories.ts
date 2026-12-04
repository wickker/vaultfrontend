import { z } from 'zod'
import { CLIENT_ENC_VERSION, EncVersionSchema } from './enc'

// Requests
export const CategoryFormSchema = z.object({
  name: z.string().trim().min(1),
  color: z.string().trim().min(1),
})

export const UpdateCategoryRequestSchema = CategoryFormSchema.merge(
  z.object({
    id: z.number(),
  })
)

// Responses
export const WireCategorySchema = z.object({
  id: z.number(),
  name: z.string(),
  color: z.string(),
  enc_version: EncVersionSchema,
})

export const CategorySchema = WireCategorySchema.omit({
  enc_version: true,
}).merge(z.object({ unreadable: z.boolean() }))

export type Category = z.infer<typeof CategorySchema>
export type CreateCategoryRequest = z.infer<typeof CategoryFormSchema>
export type UpdateCategoryRequest = z.infer<typeof UpdateCategoryRequestSchema>
export type WireCategory = z.infer<typeof WireCategorySchema>
export type WireCategoryRequest = CreateCategoryRequest & {
  enc_version: typeof CLIENT_ENC_VERSION
}
