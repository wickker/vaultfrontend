import { z } from 'zod'

const ClientEncVersionSchema = z.literal(2)

export const EncVersionSchema = z.union([z.literal(1), ClientEncVersionSchema])

export const CLIENT_ENC_VERSION = ClientEncVersionSchema.value

export type EncVersion = z.infer<typeof EncVersionSchema>
