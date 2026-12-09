export type RuntimeReadinessInput = {
  appEnv: string
  appUrl: string
  supabaseUrl: string
  supabasePublishableKeyPresent: boolean
  supabaseServiceKeyPresent: boolean
  rateLimitHmacSecretLength: number
  rateLimiterBindingAvailable: boolean
  publicRuntimeKeys: string[]
}

function isHttpsOrigin(value: string): boolean {
  try {
    const url = new URL(value)
    return url.protocol === 'https:'
      && !url.username
      && !url.password
      && url.pathname === '/'
      && !url.search
      && !url.hash
  } catch {
    return false
  }
}

function isHttpsServiceUrl(value: string): boolean {
  try {
    const url = new URL(value)
    return url.protocol === 'https:' && Boolean(url.hostname) && !url.username && !url.password
  } catch {
    return false
  }
}

/**
 * Validate deployment configuration without making a network request.
 * This is a configuration-readiness check, not proof that Supabase or
 * Cloudflare dependencies are reachable.
 */
export function getRuntimeReadinessIssues(input: RuntimeReadinessInput): string[] {
  const issues: string[] = []
  const appEnv = input.appEnv.trim().toLowerCase()

  if (input.publicRuntimeKeys.some(key => {
    const upper = key.toUpperCase()
    const compact = upper.replace(/[^A-Z0-9]/g, '')
    return upper.includes('SERVICE_ROLE')
      || compact.includes('SERVICEROLE')
      || upper.includes('DB_URL')
      || compact.includes('DBURL')
      || upper.includes('JWT_SECRET')
      || compact.includes('JWTSECRET')
      || upper.includes('PASSWORD')
  })) {
    issues.push('PUBLIC_RUNTIME_SECRET_KEY')
  }

  if (appEnv === 'development') return issues
  if (appEnv !== 'staging' && appEnv !== 'production') {
    issues.push('APP_ENV_UNSUPPORTED')
    return issues
  }

  if (!isHttpsOrigin(input.appUrl)) issues.push('APP_URL_INVALID')
  if (!isHttpsServiceUrl(input.supabaseUrl)) issues.push('SUPABASE_URL_INVALID')
  if (!input.supabasePublishableKeyPresent) issues.push('SUPABASE_PUBLIC_KEY_MISSING')
  if (!input.supabaseServiceKeyPresent) issues.push('SUPABASE_SERVER_KEY_MISSING')
  if (!Number.isInteger(input.rateLimitHmacSecretLength) || input.rateLimitHmacSecretLength < 32) {
    issues.push('RATE_LIMIT_HMAC_SECRET_INVALID')
  }
  if (!input.rateLimiterBindingAvailable) issues.push('RATE_LIMITER_BINDING_MISSING')

  return issues
}
