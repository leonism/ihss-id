import { afterEach, describe, expect, it, vi } from 'vitest'
import { buildAuthAuditRow, buildLoginFailureAuditRow, identifierFingerprint } from '../server/utils/audit'

const SECRET = 'local-test-secret-that-is-at-least-32-characters'
const OTHER = 'different-test-secret-that-is-also-32-characters'

function makeEvent(overrides: any = {}) {
  return {
    node: { req: { headers: { 'x-request-id': '11111111-1111-4111-8111-111111111111', 'user-agent': 'IHSS-Test', ...(overrides.headers || {}) } } },
    context: { cloudflare: { env: { IHSS_RATE_LIMIT_HMAC_SECRET: SECRET, ...(overrides.env || {}) } }, ...(overrides.context || {}) },
  } as any
}

afterEach(() => {
  vi.unstubAllGlobals()
})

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
      return Object.entries(value).flatMap(([key, child]) => [key, ...keys(child)])
    }
    expect(keys(password).some(key => sensitiveKey.test(key))).toBe(false)
    expect(keys(mfa).some(key => sensitiveKey.test(key))).toBe(false)
  })

  it('records user agent only as non-authoritative request metadata', () => {
    const row = buildAuthAuditRow(
      { id: '00000000-0000-4000-8000-000000000003' },
      'LOGOUT',
      'IHSS test agent',
    )
    expect(row.user_agent).toBe('IHSS test agent')
    expect(row.action).toBe('LOGIN')
  })
})

describe('identifierFingerprint', () => {
  it('uses request-scoped CF binding secret and is deterministic', async () => {
    vi.stubGlobal('useRuntimeConfig', () => { throw new Error('runtime config must not be used') })
    const event = makeEvent()
    const a = await identifierFingerprint(event, '  Alice@Example.org ')
    const b = await identifierFingerprint(event, 'alice@example.org')
    expect(a).toBe(b)
    expect(a).toMatch(/^[a-f0-9]{64}$/)
  })

  it('produces different fingerprint for different secret', async () => {
    const a = await identifierFingerprint(makeEvent(), 'alice@example.org')
    const b = await identifierFingerprint(makeEvent({ env: { IHSS_RATE_LIMIT_HMAC_SECRET: OTHER } }), 'alice@example.org')
    expect(a).not.toBe(b)
  })

  it('uses the private runtime-config secret only in local Node development', async () => {
    vi.stubGlobal('useRuntimeConfig', () => ({
      public: { appEnv: 'development' },
      ihssRateLimitHmacSecret: SECRET,
    }))
    const event = { node: { req: { headers: {} } }, context: {} } as any
    const fingerprint = await identifierFingerprint(event, 'alice@example.org')
    expect(fingerprint).toMatch(/^[a-f0-9]{64}$/)
  })

  it('does not use the runtime-config fallback in production without Cloudflare context', async () => {
    vi.stubGlobal('useRuntimeConfig', () => ({
      public: { appEnv: 'production' },
      ihssRateLimitHmacSecret: SECRET,
    }))
    vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
    const event = { node: { req: { headers: {} } }, context: {} } as any
    await expect(identifierFingerprint(event, 'alice@example.org'))
      .rejects.toMatchObject({ statusCode: 503, data: { code: 'DEPENDENCY_UNAVAILABLE' } })
  })

  it('fails closed when secret missing or invalid', async () => {
    vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
    await expect(identifierFingerprint(makeEvent({ env: { IHSS_RATE_LIMIT_HMAC_SECRET: '' } }), 'alice@example.org'))
      .rejects.toMatchObject({ statusCode: 503, data: { code: 'DEPENDENCY_UNAVAILABLE' } })
    await expect(identifierFingerprint(makeEvent({ env: { IHSS_RATE_LIMIT_HMAC_SECRET: 'short' } }), 'alice@example.org'))
      .rejects.toMatchObject({ statusCode: 503 })
  })
})

describe('buildLoginFailureAuditRow', () => {
  it('stores HMAC fingerprint and trusted CF IP, not raw identifier', async () => {
    vi.stubGlobal('getHeader', (event: any, name: string) => event.node.req.headers[name.toLowerCase()])
    vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
    const event = makeEvent({ headers: { 'cf-connecting-ip': '203.0.113.10' } })
    const row = await buildLoginFailureAuditRow(event as any, 'alice@example.org', 'invalid_credentials')
    expect(row.record_id).toBeNull()
    expect(row.user_id).toBeNull()
    expect(row.actor_type).toBe('SYSTEM')
    expect(row.action).toBe('LOGIN')
    expect(row.after_data.event).toBe('LOGIN_FAILURE')
    expect(row.after_data.reason).toBe('invalid_credentials')
    expect(row.after_data.identifier_fingerprint).toMatch(/^[a-f0-9]{64}$/)
    expect(JSON.stringify(row)).not.toContain('alice@example.org')
    expect(row.ip_address).toBe('203.0.113.10')
    expect(row.request_id).toBe('11111111-1111-4111-8111-111111111111')
  })

  it('does not trust arbitrary XFF and fails closed on missing CF edge IP', async () => {
    vi.stubGlobal('getHeader', (event: any, name: string) => event.node.req.headers[name.toLowerCase()])
    vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
    const event = makeEvent({ headers: { 'x-forwarded-for': '198.51.100.10' } })
    delete (event.node.req.headers as any)['cf-connecting-ip']
    const row = await buildLoginFailureAuditRow(event as any, 'alice@example.org', 'invalid_credentials')
    expect(row.ip_address).toBeNull()
  })
})
