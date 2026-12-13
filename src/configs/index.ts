import { z } from 'zod'

// Parsed once at startup, so a missing required variable stops the app with
// the variable's name instead of failing later as a blank key or a bad URL.
// The two seconds values stay optional strings: their own parsers fall back
// to a default for a missing or invalid value.
const ConfigSchema = z.object({
  VITE_BE_BASE_URL: z.string().url(),
  VITE_CLERK_PUBLISHABLE_KEY: z.string().min(1),
  VITE_AUTO_LOCK_SECONDS: z.string().optional(),
  VITE_UPDATE_CHECK_SECONDS: z.string().optional(),
})

export const parseConfig = (env: unknown) => {
  const parsed = ConfigSchema.safeParse(env)
  if (!parsed.success) {
    const names = parsed.error.issues.map((i) => i.path.join('.')).join(', ')
    throw new Error(`Invalid environment, check: ${names}`)
  }
  return parsed.data
}

const Config = parseConfig(import.meta.env)

export default Config
