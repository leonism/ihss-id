import { describe, expect, it } from 'vitest'
import { validateLimitMessage } from '../cloudflare/rate-limiter/src/index'

describe('rate-limit Worker input validation', () => {
  it('accepts an opaque hashed key and bounded reservation', () => {
    expect(validateLimitMessage({
      key: 'a'.repeat(64),
      token: 'token-1234567890123456',
      max: 5,
      windowMs: 900_000,
    })).toBe(true)
  })

  it('rejects raw identifiers instead of hashes', () => {
    expect(validateLimitMessage({
      key: 'alice@example.org',
      token: 'token-1234567890123456',
      max: 5,
      windowMs: 900_000,
    })).toBe(false)
  })

  it('rejects unbounded or invalid thresholds', () => {
    expect(validateLimitMessage({
      key: 'b'.repeat(64),
      token: 'token-1234567890123456',
      max: 100_000,
      windowMs: 900_000,
    })).toBe(false)
  })
})
