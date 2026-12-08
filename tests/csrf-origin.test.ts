import { describe, expect, it } from 'vitest'
import { isAllowedOrigin } from '../server/utils/auth-contract'

describe('isAllowedOrigin', () => {
  it('rejects missing origin when app url configured', () => {
    expect(isAllowedOrigin(undefined, 'https://ihss.example.com')).toBe(false)
  })
  it('rejects malformed origin', () => {
    expect(isAllowedOrigin('not-a-url', 'https://ihss.example.com')).toBe(false)
  })
  it('rejects mismatched origin', () => {
    expect(isAllowedOrigin('https://evil.example.com', 'https://ihss.example.com')).toBe(false)
  })
  it('accepts exact origin', () => {
    expect(isAllowedOrigin('https://ihss.example.com', 'https://ihss.example.com')).toBe(true)
  })
  it('allows when no configured app url (dev fallback)', () => {
    expect(isAllowedOrigin(undefined, '')).toBe(true)
  })
})
