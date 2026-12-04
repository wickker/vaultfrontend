import { z } from 'zod'

export const EncVersionSchema = z.union([z.literal(1), z.literal(2)])

export const CLIENT_ENC_VERSION = 2 as const

export type EncVersion = z.infer<typeof EncVersionSchema>
