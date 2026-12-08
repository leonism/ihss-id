import { describe, expect, it } from 'vitest'

function shouldAuditMfaEnrollment(previousFactorStatus: string): boolean {
  return previousFactorStatus !== 'verified'
}

describe('MFA enrollment audit semantics', () => {
  it('records enrollment when an owned factor transitions from unverified', () => {
    expect(shouldAuditMfaEnrollment('unverified')).toBe(true)
  })

  it('does not record MFA_ENROLLED for a routine challenge on a verified factor', () => {
    expect(shouldAuditMfaEnrollment('verified')).toBe(false)
  })
})
