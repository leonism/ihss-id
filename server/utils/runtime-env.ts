type EnvMap = Record<string, string | undefined>

const REQUIRED_IN_PRODUCTION = [
  'NUXT_PUBLIC_APP_URL',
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

export function exposedServerOnlyEnv(env: EnvMap): string[] {
  // Server-only values must never be exposed via public runtime naming.
  return SERVER_ONLY.filter((key) => {
    const publicName = `NUXT_PUBLIC_${key}`
    const value = env[publicName]
    return typeof value === 'string' && value.trim().length > 0
  })
}

export function invalidPublicRuntimeConfig(publicConfig: Record<string, unknown>): string[] {
  const bad: string[] = []
  for (const key of Object.keys(publicConfig)) {
    const upper = key.toUpperCase()
    const compact = upper.replace(/[^A-Z0-9]/g, '')
    if (
      upper.includes('SERVICE_ROLE') || compact.includes('SERVICEROLE') ||
      upper.includes('DB_URL') || compact.includes('DBURL') ||
      upper.includes('JWT_SECRET') || compact.includes('JWTSECRET') ||
      upper.includes('PASSWORD')
    ) {
      bad.push(key)
    }
  }
  return bad
}
