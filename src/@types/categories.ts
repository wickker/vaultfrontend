import { z } from 'zod'
import { CLIENT_ENC_VERSION, EncVersionSchema } from './enc'
import { CategoryColor } from '@/utils/constants/enums'

export const CategoryColorSchema = z.nativeEnum(CategoryColor)

// Requests
export const CategoryFormSchema = z.object({
  name: z.string().trim().min(1),
  color: CategoryColorSchema,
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
  // The API stores any color string, and the color is not sealed. A stored
  // color outside the palette falls back to the default instead of failing
  // the whole list.
  color: CategoryColorSchema.catch(CategoryColor.YELLOW),
  enc_version: EncVersionSchema,
})

export const CategorySchema = WireCategorySchema.omit({
  enc_version: true,
}).merge(z.object({ unreadable: z.boolean() }))

export const WireCategoriesSchema = z.array(WireCategorySchema)

export type Category = z.infer<typeof CategorySchema>
export type CreateCategoryRequest = z.infer<typeof CategoryFormSchema>
export type UpdateCategoryRequest = z.infer<typeof UpdateCategoryRequestSchema>
export type WireCategory = z.infer<typeof WireCategorySchema>
export type WireCategoryRequest = CreateCategoryRequest & {
  enc_version: typeof CLIENT_ENC_VERSION
}
