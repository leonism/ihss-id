import { afterEach, describe, expect, it, vi } from 'vitest'
import { getRateLimitHmacSecret } from '../server/utils/cloudflare-env'
import { getTrustedClientIp, hashRateLimitKey } from '../server/utils/rate-limit'

const SECRET = 'local-test-secret-that-is-at-least-32-characters'
const OTHER = 'different-test-secret-that-is-also-32-characters'

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('getRateLimitHmacSecret', () => {
  it('reads the canonical Cloudflare secret binding', () => {
    const event = { context: { cloudflare: { env: { IHSS_RATE_LIMIT_HMAC_SECRET: SECRET } } } } as any
    expect(getRateLimitHmacSecret(event)).toBe(SECRET)
  })

  it('accepts the Nuxt-prefixed Cloudflare secret binding alias', () => {
    const event = { context: { cloudflare: { env: { NUXT_IHSS_RATE_LIMIT_HMAC_SECRET: SECRET } } } } as any
    expect(getRateLimitHmacSecret(event)).toBe(SECRET)
  })

  it('prefers the canonical binding when both names are present', () => {
    const event = {
      context: {
        cloudflare: {
          env: {
            IHSS_RATE_LIMIT_HMAC_SECRET: SECRET,
            NUXT_IHSS_RATE_LIMIT_HMAC_SECRET: OTHER,
          },
        },
      },
    } as any
    expect(getRateLimitHmacSecret(event)).toBe(SECRET)
  })

  it('fails closed in Cloudflare when neither binding exists', () => {
    const event = { context: { cloudflare: { env: {} } } } as any
    expect(getRateLimitHmacSecret(event)).toBeUndefined()
  })
})

describe('hashRateLimitKey', () => {
  it('returns deterministic HMAC-SHA256 hex for same input and secret', async () => {
    const one = await hashRateLimitKey('login:identifier:alice@example.org', SECRET)
    const two = await hashRateLimitKey('login:identifier:alice@example.org', SECRET)
    expect(one).toBe(two)
    expect(one).toMatch(/^[a-f0-9]{64}$/)
  })

  it('does not expose the original identifier and differs by secret', async () => {
    const one = await hashRateLimitKey('login:identifier:alice@example.org', SECRET)
    const differentSecret = await hashRateLimitKey('login:identifier:alice@example.org', OTHER)
    expect(one).not.toContain('alice')
    expect(differentSecret).not.toBe(one)
  })

  it('rejects short or missing secret', async () => {
    await expect(hashRateLimitKey('x', '')).rejects.toThrow(/at least 32/)
    await expect(hashRateLimitKey('x', 'short')).rejects.toThrow(/at least 32/)
  })
})

describe('getTrustedClientIp', () => {
  it('uses cf-connecting-ip only in Cloudflare context', () => {
    const event = {
      node: { req: { headers: { 'cf-connecting-ip': '203.0.113.10' } } },
      context: { cloudflare: { env: {} } },
    } as any
    expect(getTrustedClientIp(event)).toBe('203.0.113.10')
  })

  it('rejects malformed edge IP and missing CF metadata', () => {
    const missing = { node: { req: { headers: {} } }, context: { cloudflare: { env: {} } } } as any
    const malformed = { node: { req: { headers: { 'cf-connecting-ip': 'bad,203.0.113.1' } } }, context: { cloudflare: { env: {} } } } as any
    const tooLong = { node: { req: { headers: { 'cf-connecting-ip': 'a'.repeat(65) } } }, context: { cloudflare: { env: {} } } } as any
    expect(getTrustedClientIp(missing)).toBeUndefined()
    expect(getTrustedClientIp(malformed)).toBeUndefined()
    expect(getTrustedClientIp(tooLong)).toBeUndefined()
  })

  it('does not trust arbitrary X-Forwarded-For in Cloudflare runtime', () => {
    const event = {
      node: { req: { headers: { 'x-forwarded-for': '198.51.100.10' } } },
      context: { cloudflare: { env: {} } },
    } as any
    expect(getTrustedClientIp(event)).toBeUndefined()
  })

  it('fails closed in production outside Cloudflare context', () => {
    vi.stubGlobal('useRuntimeConfig', () => ({ public: { appEnv: 'production' } }))
    const event = { node: { req: { headers: { 'x-forwarded-for': '198.51.100.10' } } }, context: {} } as any
    expect(getTrustedClientIp(event)).toBeUndefined()
  })

  it('returns localhost in non-production outside Cloudflare context', () => {
    vi.stubGlobal('useRuntimeConfig', () => ({ public: { appEnv: 'development' } }))
    const event = { node: { req: { headers: {} } }, context: {} } as any
    expect(getTrustedClientIp(event)).toBe('127.0.0.1')
  })
})
