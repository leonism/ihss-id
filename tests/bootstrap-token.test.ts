import { describe, expect, it } from 'vitest'
import { constantTimeTokenMatch } from '../server/utils/bootstrap-token'

describe('temporary bootstrap token guard', () => {
  it('accepts only an exact non-empty token', () => {
    expect(constantTimeTokenMatch('secret-token', 'secret-token')).toBe(true)
    expect(constantTimeTokenMatch('secret-token', 'secret-token-extra')).toBe(false)
    expect(constantTimeTokenMatch('secret-token', 'secret-t0ken')).toBe(false)
    expect(constantTimeTokenMatch('', '')).toBe(false)
  })
})
