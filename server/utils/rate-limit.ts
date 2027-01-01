import { getHeader } from 'h3'
import type { H3Event } from 'h3'
import { getCloudflareContext, getRateLimitHmacSecret } from './cloudflare-env'

export type RateLimitLease = {
  allowed: boolean
  retryAfterSeconds: number
  release: () => Promise<void>
}

export function getTrustedClientIp(event: H3Event): string | undefined {
  // Trust cf-connecting-ip only when the request is actually running in the
  // Cloudflare Worker context. Never accept a forwarded header in Node prod.
  const cloudflare = getCloudflareContext(event)
  if (cloudflare) {
    const edgeIp = getHeader(event, 'cf-connecting-ip')?.trim()
    if (edgeIp && edgeIp.length <= 64 && !edgeIp.includes(',')) return edgeIp
    // A Cloudflare request without edge IP metadata must fail closed.
    return undefined
  }

  const appEnv = String(useRuntimeConfig(event).public.appEnv || '').toLowerCase()
  return appEnv === 'production' ? undefined : '127.0.0.1'
}

export async function hashRateLimitKey(value: string, secret: string): Promise<string> {
  if (!secret || secret.length < 32) {
    throw new Error('A rate-limit HMAC secret of at least 32 characters is required')
  }
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  )
  const signature = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(value))
  return Array.from(new Uint8Array(signature), byte => byte.toString(16).padStart(2, '0')).join('')
}

function requireHmacSecret(event: H3Event): string {
  const secret = getRateLimitHmacSecret(event)
  if (!secret || secret.length < 32) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication rate-limit key is not configured',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }
  return secret
}

async function callRateLimitService(
  event: H3Event,
  action: 'reserve' | 'release',
  key: string,
  token: string,
  max: number,
  windowMs: number,
): Promise<{ allowed: boolean; retryAfterSeconds: number }> {
  const cloudflareEnv = getCloudflareContext(event)?.env
  const service = cloudflareEnv?.IHSS_RATE_LIMITER
  const durableObjects = cloudflareEnv?.IHSS_RATE_LIMIT_COUNTER
  if (!service && !durableObjects) {
    const appEnv = String(useRuntimeConfig(event).public.appEnv || '').toLowerCase()
    if (!getCloudflareContext(event) && appEnv !== 'production') return { allowed: true, retryAfterSeconds: 0 }
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication rate-limit backend is not configured',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }

  const secret = requireHmacSecret(event)
  const hashedKey = await hashRateLimitKey(key, secret)
  const payload = JSON.stringify({
    key: hashedKey,
    token,
    max,
    windowMs,
  })
  const init: RequestInit = {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: payload,
  }
  const response = service
    ? await service.fetch(`https://ihss-rate-limiter/${action}`, init)
    : await durableObjects!.getByName(hashedKey).fetch(
        new Request(`https://rate-limit.internal/${action}`, init),
      )

  if (!response.ok && response.status !== 429) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication rate-limit service is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }

  const result = await response.json() as { allowed?: boolean; retryAfterSeconds?: number }
  return {
    allowed: result.allowed === true && response.status !== 429,
    retryAfterSeconds: Math.max(1, Number(result.retryAfterSeconds || 1)),
  }
}

async function reserve(
  event: H3Event,
  key: string,
  max: number,
  windowMs: number,
): Promise<RateLimitLease> {
  const token = crypto.randomUUID()
  const result = await callRateLimitService(event, 'reserve', key, token, max, windowMs)
  return {
    ...result,
    release: async () => {
      const env = getCloudflareContext(event)?.env
      if (!env?.IHSS_RATE_LIMITER && !env?.IHSS_RATE_LIMIT_COUNTER) return
      await callRateLimitService(event, 'release', key, token, max, windowMs)
    },
  }
}

export async function reserveAuthenticationAttempts(event: H3Event, identifier: string): Promise<RateLimitLease> {
  const ip = getTrustedClientIp(event)
  if (!ip) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Trusted client IP is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }

  const identifierLease = await reserve(event, `login:identifier:${identifier.trim().toLowerCase()}`, 5, 15 * 60 * 1000)
  if (!identifierLease.allowed) return identifierLease

  let ipLease: RateLimitLease
  try {
    ipLease = await reserve(event, `login:ip:${ip}`, 20, 15 * 60 * 1000)
  } catch (error) {
    await identifierLease.release().catch(() => {})
    throw error
  }

  if (!ipLease.allowed) {
    await identifierLease.release().catch(() => {})
    return ipLease
  }

  return {
    allowed: true,
    retryAfterSeconds: 0,
    release: async () => {
      await Promise.all([identifierLease.release(), ipLease.release()])
    },
  }
}

/**
 * Recovery attempts are counted whether the identifier exists or not.
 * This prevents account enumeration through different rate-limit behavior.
 */
export async function reservePasswordRecoveryAttempt(event: H3Event, identifier: string): Promise<RateLimitLease> {
  const ip = getTrustedClientIp(event)
  if (!ip) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Trusted client IP is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }

  const identifierLease = await reserve(event, `password-recovery:identifier:${identifier.trim().toLowerCase()}`, 10, 15 * 60 * 1000)
  if (!identifierLease.allowed) return identifierLease

  let ipLease: RateLimitLease
  try {
    ipLease = await reserve(event, `password-recovery:ip:${ip}`, 20, 15 * 60 * 1000)
  } catch (error) {
    await identifierLease.release().catch(() => {})
    throw error
  }

  if (!ipLease.allowed) {
    await identifierLease.release().catch(() => {})
    return ipLease
  }

  // Recovery attempts are deliberately not released. The policy counts all
  // requests, including requests for accounts that do not exist.
  return {
    allowed: true,
    retryAfterSeconds: 0,
    release: async () => {},
  }
}
