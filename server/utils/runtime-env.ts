type EnvMap = Record<string, string | undefined>

const REQUIRED_IN_PRODUCTION = [
  'NUXT_PUBLIC_SUPABASE_URL',
  'NUXT_PUBLIC_SUPABASE_ANON_KEY',
] as const

const SERVER_ONLY = [
  'SUPABASE_SERVICE_ROLE_KEY',
  'SUPABASE_DB_URL',
  'SUPABASE_JWT_SECRET',
] as const

export function missingRequiredEnv(env: EnvMap, appEnv: string): string[] {
  if (appEnv !== 'production') return []
  return REQUIRED_IN_PRODUCTION.filter((key) => !env[key]?.trim())
}

export function exposedServerOnlyEnv(publicEnv: EnvMap): string[] {
  // Guard against accidental public exposure via NUXT_PUBLIC_ naming.
  return SERVER_ONLY.filter((key) => key.startsWith('NUXT_PUBLIC_') && !!publicEnv[key])
}
