import { RecordType } from '@/@types/recordTypes'
import { UNREADABLE_LABEL } from '@/utils/constants/commons'
import { BuiltInRecordType } from '@/utils/constants/enums'

export const recordTypeLabel = (type: RecordType) => {
  if (type.kind === 'builtin') return type.name
  return type.unreadable ? UNREADABLE_LABEL : type.name
}

// A type that won't decrypt hides its value whatever its switch says.
export const isValueHidden = (type: RecordType) => {
  if (type.kind === 'custom') return type.unreadable || type.isHidden
  return (
    type.name === BuiltInRecordType.PASSWORD ||
    type.name === BuiltInRecordType.PIN
  )
}
