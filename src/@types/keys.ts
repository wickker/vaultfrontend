import { z } from 'zod'
import type { KeyBundle, KeyVerifier, PasswordKeyCopy } from '@/crypto'

const KdfParamsSchema = z.object({
  algorithm: z.literal('argon2id'),
  memory_kib: z.number(),
  iterations: z.number(),
  parallelism: z.number(),
})

export type StoredKeyBundle = KeyBundle & { has_verifier: boolean }

export const KeyBundleSchema = z.object({
  version: z.literal(1),
  kdf_params: KdfParamsSchema,
  kdf_salt: z.string(),
  wrapped_key_password: z.string(),
  wrapped_key_recovery: z.string(),
  has_verifier: z.boolean(),
}) satisfies z.ZodType<StoredKeyBundle>

export type CreateKeysRequest = KeyBundle & { verifier: KeyVerifier }

export type UpdatePasswordRequest = PasswordKeyCopy & { verifier: KeyVerifier }

export type SetKeyVerifierRequest = { verifier: KeyVerifier }
