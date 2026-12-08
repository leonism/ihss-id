import { describe, expect, it } from 'vitest'
import { shouldRecordMfaEnrollment } from '../server/utils/audit'

describe('MFA enrollment audit semantics', () => {
  it('records enrollment when an owned factor transitions from unverified', () => {
    expect(shouldRecordMfaEnrollment('unverified')).toBe(true)
  })

  it('does not record MFA_ENROLLED for a routine challenge on a verified factor', () => {
    expect(shouldRecordMfaEnrollment('verified')).toBe(false)
  })
})
