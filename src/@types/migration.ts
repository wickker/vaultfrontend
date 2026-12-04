import { z } from 'zod'

export const MigrationStatusSchema = z.object({
  categories: z.number(),
  items: z.number(),
  records: z.number(),
  total: z.number(),
})

export type MigrationStatus = z.infer<typeof MigrationStatusSchema>
