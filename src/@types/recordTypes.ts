import { z } from 'zod'
import { CLIENT_ENC_VERSION, EncVersionSchema } from './enc'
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

export const OwnRecordTypeSchema = CustomRefSchema.and(CustomRecordTypeSchema)

export const RecordTypeSchema = z.union([BuiltInRefSchema, OwnRecordTypeSchema])

export const WireRecordTypeSchema = z.object({
  id: z.number(),
  name: z.string(),
  is_hidden: z.boolean(),
  enc_version: EncVersionSchema,
})

// Only the list of your types says how many records use each one.
export const WireRecordTypesSchema = z.array(
  WireRecordTypeSchema.extend({ record_count: z.number() })
)

export type CustomRecordType = z.infer<typeof CustomRecordTypeSchema>
export type OwnRecordType = z.infer<typeof OwnRecordTypeSchema>
export type ListedRecordType = OwnRecordType & { recordCount: number }
export type RecordType = z.infer<typeof RecordTypeSchema>
export type RecordTypeRef = z.infer<typeof RecordTypeRefSchema>
export type WireRecordType = z.infer<typeof WireRecordTypeSchema>
export type WireRecordTypeRequest = {
  name: string
  is_hidden: boolean
  enc_version: typeof CLIENT_ENC_VERSION
}
