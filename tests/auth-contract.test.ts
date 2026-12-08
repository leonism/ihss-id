import { describe, expect, it } from 'vitest'
import { exposedServerOnlyEnv } from '../server/utils/runtime-env'
import { rateLimit } from '../server/utils/rate-limit'

describe('rateLimit', () => {
  it('blocks after max within window', () => {
    const key = `k:${Math.random()}`
    expect(rateLimit(key, 2, 1000)).toBe(true)
    expect(rateLimit(key, 2, 1000)).toBe(true)
    expect(rateLimit(key, 2, 1000)).toBe(false)
  })
})

describe('exposedServerOnlyEnv regression', () => {
  it('detects public-prefixed service role', () => {
    expect(exposedServerOnlyEnv({ NUXT_PUBLIC_SUPABASE_SERVICE_ROLE_KEY: 'x' })).toContain('SUPABASE_SERVICE_ROLE_KEY')
  })
})
