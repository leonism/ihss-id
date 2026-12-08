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
    expect(keys(password).some(key => sensitiveKey.test(key))).toBe(false)
    expect(keys(mfa).some(key => sensitiveKey.test(key))).toBe(false)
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


describe('anonymous login-failure audit rows', () => {
  it('stores an HMAC fingerprint, UUID request ID and only trusted edge metadata', async () => {
    const event = {
      context: { cloudflare: { env: { IHSS_RATE_LIMIT_HMAC_SECRET: 'local-test-secret-that-is-at-least-32-characters' } } },
      node: { req: { headers: { 'cf-connecting-ip': '203.0.113.10', 'user-agent': 'IHSS test agent' } } },
    } as any
    const { buildLoginFailureAuditRow } = await import('../server/utils/audit')
    const row = await buildLoginFailureAuditRow(event, ' Alice@Example.org ', 'unknown_identifier')
    expect(row.user_id).toBeNull()
    expect(row.record_id).toBeNull()
    expect(row.actor_type).toBe('SYSTEM')
    expect(row.action).toBe('LOGIN')
    expect(row.request_id).toMatch(/^[0-9a-f-]{36}$/i)
    expect(row.ip_address).toBe('203.0.113.10')
    expect(row.user_agent).toBe('IHSS test agent')
    expect(row.after_data.event).toBe('LOGIN_FAILURE')
    expect(row.after_data.reason).toBe('unknown_identifier')
    expect(row.after_data.identifier_fingerprint).toMatch(/^[a-f0-9]{64}$/)
    expect(JSON.stringify(row)).not.toContain('Alice@Example.org')
  })
})
