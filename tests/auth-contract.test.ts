import { describe, expect, it } from 'vitest'
import { exposedServerOnlyEnv } from '../server/utils/runtime-env'
import { hashRateLimitKey } from '../server/utils/rate-limit'

describe('rate-limit key hashing', () => {
  it('creates a stable opaque digest rather than retaining identifiers', async () => {
    const key = await hashRateLimitKey('login:id:alice@example.org', 'local-test-secret-that-is-at-least-32-characters')
    expect(key).toMatch(/^[a-f0-9]{64}$/)
    expect(key).not.toContain('alice')
    expect(await hashRateLimitKey('login:id:alice@example.org', 'different-test-secret-that-is-also-32-characters')).not.toBe(key)
    expect(await hashRateLimitKey('login:id:alice@example.org', 'different-test-secret-that-is-also-32-characters')).not.toBe(key)
    expect(await hashRateLimitKey('login:id:alice@example.org', 'local-test-secret-that-is-at-least-32-characters')).toBe(key)
  })
})

describe('exposedServerOnlyEnv regression', () => {
  it('detects public-prefixed service role', () => {
    expect(exposedServerOnlyEnv({ NUXT_PUBLIC_SUPABASE_SERVICE_ROLE_KEY: 'x' })).toContain('SUPABASE_SERVICE_ROLE_KEY')
  })
})
