import type { H3Event } from 'h3'

export type RateLimitService = {
  fetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response>
}

export type CloudflareRuntimeEnv = {
  SUPABASE_SERVICE_ROLE_KEY?: string
  SUPABASE_SECRET_KEY?: string
  IHSS_RATE_LIMITER?: RateLimitService
  IHSS_RATE_LIMIT_HMAC_SECRET?: string
}

export function getCloudflareContext(event: H3Event): { env?: CloudflareRuntimeEnv } | undefined {
  return (event.context as typeof event.context & { cloudflare?: { env?: CloudflareRuntimeEnv } }).cloudflare
}

export function getRateLimitHmacSecret(event: H3Event): string | undefined {
  const secret = getCloudflareContext(event)?.env?.IHSS_RATE_LIMIT_HMAC_SECRET
  return typeof secret === 'string' && secret.length > 0 ? secret : undefined
}
