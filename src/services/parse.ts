import { ZodType, ZodTypeDef } from 'zod'

export class ResponseError extends Error {
  constructor(readonly issues: unknown) {
    super('The server sent a response Vault could not read. Reload the app.')
    this.name = 'ResponseError'
  }
}

export const parse = <T>(
  schema: ZodType<T, ZodTypeDef, unknown>,
  data: unknown
): T => {
  const result = schema.safeParse(data)
  if (!result.success) throw new ResponseError(result.error)
  return result.data
}
