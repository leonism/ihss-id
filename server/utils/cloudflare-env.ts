import type { H3Event } from 'h3'

export type RateLimitService = {
  fetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response>
}

export type RateLimitDurableObjectNamespace = {
  getByName(name: string): RateLimitService
}

export type CloudflareRuntimeEnv = {
  SUPABASE_SERVICE_ROLE_KEY?: string
  SUPABASE_SECRET_KEY?: string
  IHSS_RATE_LIMITER?: RateLimitService
  IHSS_RATE_LIMIT_COUNTER?: RateLimitDurableObjectNamespace
  IHSS_RATE_LIMIT_HMAC_SECRET?: string
  // Backward-compatible alias for Cloudflare dashboard values created with Nuxt's
  // private runtime-config naming convention.
  NUXT_IHSS_RATE_LIMIT_HMAC_SECRET?: string
}

export function getCloudflareContext(event: H3Event): { env?: CloudflareRuntimeEnv } | undefined {
  return (event.context as typeof event.context & { cloudflare?: { env?: CloudflareRuntimeEnv } }).cloudflare
}

export function getRateLimitHmacSecret(event: H3Event): string | undefined {
  const cloudflare = getCloudflareContext(event)

  // In Cloudflare, the request-scoped Worker secret is the sole source of truth.
  // Accept the Nuxt-prefixed alias as well because Cloudflare dashboard secrets
  // are sometimes created using the runtime-config environment variable name.
  // If a Cloudflare context exists but neither binding is present, fail closed.
  if (cloudflare) {
    const secret = cloudflare.env?.IHSS_RATE_LIMIT_HMAC_SECRET
      || cloudflare.env?.NUXT_IHSS_RATE_LIMIT_HMAC_SECRET
    return typeof secret === 'string' && secret.length > 0 ? secret : undefined
  }

  // Node-based local development may use a private Nuxt runtime-config value.
  // Never use this fallback in staging or production, or in any Worker context.
  const config = useRuntimeConfig(event)
  const appEnv = String(config.public.appEnv || '').toLowerCase()
  if (appEnv !== 'development') return undefined

  const localSecret = config.ihssRateLimitHmacSecret
  return typeof localSecret === 'string' && localSecret.length > 0 ? localSecret : undefined
}
