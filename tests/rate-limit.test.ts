import { describe, expect, it } from 'vitest'
import { getTrustedClientIp, hashRateLimitKey } from '../server/utils/rate-limit'

describe('distributed authentication rate limiting helpers', () => {
  it('hashes rate-limit keys without persisting the original value', async () => {
    const one = await hashRateLimitKey('login:identifier:alice@example.org')
    const two = await hashRateLimitKey('login:identifier:alice@example.org')
    expect(one).toBe(two)
    expect(one).toMatch(/^[a-f0-9]{64}$/)
    expect(one).not.toContain('alice')
  })

  it('derives the client IP from Cloudflare trusted metadata', () => {
    const event = {
      node: { req: { headers: { 'cf-connecting-ip': '203.0.113.10' } } },
      context: { cloudflare: { env: {} } },
    } as any
    expect(getTrustedClientIp(event)).toBe('203.0.113.10')
  })

  it('does not fall back to an arbitrary forwarded-for value in a Cloudflare runtime', () => {
    const event = {
      node: { req: { headers: { 'x-forwarded-for': '198.51.100.10' } } },
      context: { cloudflare: { env: {} } },
    } as any
    expect(getTrustedClientIp(event)).toBeUndefined()
  })
})
