import { z } from 'zod'
import { EncVersionSchema } from './enc'
import { BuiltInRecordType } from '@/utils/constants/enums'

export const BuiltInRecordTypeSchema = z.nativeEnum(BuiltInRecordType)

const BuiltInRefSchema = z.object({
  kind: z.literal('builtin'),
  name: BuiltInRecordTypeSchema,
})

const CustomRefSchema = z.object({ kind: z.literal('custom'), id: z.number() })

// What a write names: a built-in type by its name, one of yours by its id.
export const RecordTypeRefSchema = z.discriminatedUnion('kind', [
  BuiltInRefSchema,
  CustomRefSchema,
])

const CustomRecordTypeSchema = z.discriminatedUnion('unreadable', [
  z.object({
    id: z.number(),
    unreadable: z.literal(false),
    name: z.string(),
    isHidden: z.boolean(),
  }),
  z.object({
    id: z.number(),
    unreadable: z.literal(true),
    isHidden: z.boolean(),
  }),
])

export const RecordTypeSchema = z.union([
  BuiltInRefSchema,
  CustomRefSchema.and(CustomRecordTypeSchema),
])

export const WireRecordTypeSchema = z.object({
  id: z.number(),
  name: z.string(),
  is_hidden: z.boolean(),
  enc_version: EncVersionSchema,
})

export type CustomRecordType = z.infer<typeof CustomRecordTypeSchema>
export type RecordType = z.infer<typeof RecordTypeSchema>
export type RecordTypeRef = z.infer<typeof RecordTypeRefSchema>
export type WireRecordType = z.infer<typeof WireRecordTypeSchema>
