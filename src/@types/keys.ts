import { z } from 'zod'
import type { KeyBundle, PasswordKeyCopy } from '@/crypto'

const KdfParamsSchema = z.object({
  algorithm: z.literal('argon2id'),
  memory_kib: z.number(),
  iterations: z.number(),
  parallelism: z.number(),
})

export const KeyBundleSchema = z.object({
  version: z.literal(1),
  kdf_params: KdfParamsSchema,
  kdf_salt: z.string(),
  wrapped_key_password: z.string(),
  wrapped_key_recovery: z.string(),
}) satisfies z.ZodType<KeyBundle>

export type CreateKeysRequest = KeyBundle

export type UpdatePasswordRequest = PasswordKeyCopy
