import { describe, expect, it } from 'vitest'
import { isValidRequestId } from '../server/utils/auth-contract'

describe('request ID validation', () => {
  it('accepts canonical UUID v4 and v7 values', () => {
    expect(isValidRequestId('00000000-0000-4000-8000-000000000001')).toBe(true)
    expect(isValidRequestId('018f47a0-7b3c-7cc1-9a1b-2ef4c0b2a100')).toBe(true)
  })

  it('rejects non-UUID legacy IDs and malformed values', () => {
    expect(isValidRequestId('req_00000000-0000-4000-8000-000000000001')).toBe(false)
    expect(isValidRequestId('not-a-uuid')).toBe(false)
    expect(isValidRequestId(null)).toBe(false)
  })
})
