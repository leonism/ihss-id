import { describe, expect, it } from 'vitest'
import { buildAuthAuditRow } from '../server/utils/audit'

describe('authentication audit events', () => {
  it('uses only a known application subject and the canonical action enum', () => {
    const login = buildAuthAuditRow({ id: '00000000-0000-4000-8000-000000000001' }, 'LOGIN')
    expect(login.user_id).toBe(login.record_id)
    expect(login.actor_type).toBe('USER')
    expect(login.action).toBe('LOGIN')
    expect(login.table_name).toBe('auth')
    expect(login.after_data).toEqual({ event: 'LOGIN' })
    expect(login.request_id).toBeNull()
    expect(login.ip_address).toBeNull()
  })

  it('stores password and MFA events as UPDATE without credential material', () => {
    const password = buildAuthAuditRow({ id: '00000000-0000-4000-8000-000000000002' }, 'PASSWORD_CHANGE')
    const mfa = buildAuthAuditRow({ id: '00000000-0000-4000-8000-000000000002' }, 'MFA_ENROLLED')
    expect(password.action).toBe('UPDATE')
    expect(mfa.action).toBe('UPDATE')
    const sensitiveKey = /password|token|secret|otp/i
    const keys = (value: unknown): string[] => {
      if (!value || typeof value !== 'object') return []
      return Object.entries(value).flatMap(([key, child]) => [
        key,
        ...keys(child),
      ])
    }
    expect(keys(password)).not.toContain(expect.stringMatching(sensitiveKey))
    expect(keys(mfa)).not.toContain(expect.stringMatching(sensitiveKey))
    expect(password.after_data).toEqual({ event: 'PASSWORD_CHANGE' })
    expect(mfa.after_data).toEqual({ event: 'MFA_ENROLLED' })
  })

  it('records user agent only as non-authoritative request metadata', () => {
    const row = buildAuthAuditRow(
      { id: '00000000-0000-4000-8000-000000000003' },
      'LOGOUT',
      'IHSS test agent',
    )
    expect(row.user_agent).toBe('IHSS test agent')
    expect(row.action).toBe('LOGIN')
    expect(row.after_data).toEqual({ event: 'LOGOUT' })
  })
})
