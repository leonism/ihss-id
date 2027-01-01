import { getCloudflareContext, getRateLimitHmacSecret } from '../utils/cloudflare-env'
import { getRuntimeReadinessIssues } from '../utils/runtime-readiness'

export default defineEventHandler((event) => {
  const config = useRuntimeConfig(event)
  const cloudflareEnv = getCloudflareContext(event)?.env
  const rateLimitSecret = getRateLimitHmacSecret(event)
  const serverKey = config.supabaseServiceRoleKey
    || cloudflareEnv?.SUPABASE_SECRET_KEY
    || cloudflareEnv?.SUPABASE_SERVICE_ROLE_KEY
  const rateLimiter = cloudflareEnv?.IHSS_RATE_LIMITER
  const rateLimitCounter = cloudflareEnv?.IHSS_RATE_LIMIT_COUNTER

  const issues = getRuntimeReadinessIssues({
    appEnv: String(config.public.appEnv || 'development'),
    appUrl: String(config.public.appUrl || ''),
    supabaseUrl: String(config.public.supabaseUrl || ''),
    supabasePublishableKeyPresent: Boolean(
      String(config.public.supabasePublishableKey || config.public.supabaseAnonKey || '').trim(),
    ),
    supabaseServiceKeyPresent: Boolean(typeof serverKey === 'string' && serverKey.trim()),
    rateLimitHmacSecretLength: rateLimitSecret?.length || 0,
    rateLimiterBindingAvailable: typeof rateLimiter?.fetch === 'function'
      || typeof rateLimitCounter?.getByName === 'function',
    publicRuntimeKeys: Object.keys(config.public as Record<string, unknown>),
  })

  setHeader(event, 'Cache-Control', 'no-store')
  setHeader(event, 'X-Content-Type-Options', 'nosniff')

  const ready = issues.length === 0
  setResponseStatus(event, ready ? 200 : 503)

  // Do not reveal which secret/binding is missing or echo any config values.
  return {
    status: ready ? 'ready' : 'not_ready',
    service: 'ihss',
    timestamp: new Date().toISOString(),
  }
})
