import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  reserveAuthenticationAttempts: vi.fn(),
  requireIdentity: vi.fn(),
  toSessionSummary: vi.fn((id: any, mfa=false) => ({ user: { id: id.id }, mfa_required: mfa })),
  writeAuthAuditEvent: vi.fn(),
  writeLoginFailureAuditEvent: vi.fn(),
  createSupabaseServiceClient: vi.fn(),
  createSupabaseServerClient: vi.fn(),
}))

vi.mock('../server/utils/rate-limit', () => ({
  reserveAuthenticationAttempts: mocks.reserveAuthenticationAttempts,
}))
vi.mock('../server/utils/identity', () => ({
  requireIdentity: mocks.requireIdentity,
  toSessionSummary: mocks.toSessionSummary,
}))
vi.mock('../server/utils/audit', () => ({
  writeAuthAuditEvent: mocks.writeAuthAuditEvent,
  writeLoginFailureAuditEvent: mocks.writeLoginFailureAuditEvent,
}))
vi.mock('../server/utils/auth-contract', async () => {
  const actual = await vi.importActual<any>('../server/utils/auth-contract')
  return {
    ...actual,
    ok: (event: any, data: any, statusCode = 200) => { event._status = statusCode; return { success: true, data, meta: { request_id: 'r', timestamp: 't' } } },
    fail: (_event: any, statusCode: number, code: string, message: string) => {
      const err: any = new Error(message)
      err.statusCode = statusCode; err.data = { error: { code, message } }; throw err
    },
  }
})

function stubGlobals() {
  vi.stubGlobal('defineEventHandler', (fn: any) => fn)
  vi.stubGlobal('readBody', async (event: any) => event._body)
  vi.stubGlobal('setHeader', vi.fn())
  vi.stubGlobal('getHeader', (event: any, name: string) => event.node?.req?.headers?.[name.toLowerCase()])
  vi.stubGlobal('setResponseStatus', vi.fn())
  vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage || input.data?.error?.code || 'err'), input))
  vi.stubGlobal('createSupabaseServiceClient', mocks.createSupabaseServiceClient)
  vi.stubGlobal('createSupabaseServerClient', mocks.createSupabaseServerClient)
  vi.stubGlobal('useRuntimeConfig', () => ({ public: { appUrl: 'http://localhost:3000', appEnv: 'development' } }))
}

function makeEvent(body: any) {
  return { _body: body, node: { req: { headers: {} } }, context: {} } as any
}

function lease(allowed = true, retryAfterSeconds = 0) {
  return { allowed, retryAfterSeconds, release: vi.fn().mockResolvedValue(undefined) }
}

describe('POST /api/v1/auth/login', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    mocks.writeLoginFailureAuditEvent.mockResolvedValue(undefined)
    mocks.writeAuthAuditEvent.mockResolvedValue(undefined)
    mocks.toSessionSummary.mockImplementation((id: any, mfa=false) => ({ user: { id: id.id }, mfa_required: mfa }))
    stubGlobals()
  })
  afterEach(() => { vi.unstubAllGlobals() })

  it('audits unknown identifier and returns generic 401', async () => {
    const l = lease()
    mocks.reserveAuthenticationAttempts.mockResolvedValue(l)
    mocks.createSupabaseServiceClient.mockReturnValue({
      from: () => ({ select: () => ({ ilike: () => ({ maybeSingle: async () => ({ data: null, error: null }) }) }) }),
    })
    const handler = (await import('../server/api/v1/auth/login.post')).default as any
    await expect(handler(makeEvent({ identifier: 'nouser', password: 'pw' }))).rejects.toMatchObject({ statusCode: 401, data: { error: { code: 'UNAUTHENTICATED' } } })
    expect(mocks.writeLoginFailureAuditEvent).toHaveBeenCalledWith(expect.anything(), 'nouser', 'unknown_identifier')
    expect(l.release).not.toHaveBeenCalled() // failed attempt keeps reservation
  })

  it('returns 503 when failure-audit persistence unavailable (no enumeration leak)', async () => {
    const l = lease()
    mocks.reserveAuthenticationAttempts.mockResolvedValue(l)
    mocks.createSupabaseServiceClient.mockReturnValue({
      from: () => ({ select: () => ({ ilike: () => ({ maybeSingle: async () => ({ data: null, error: null }) }) }) }),
    })
    mocks.writeLoginFailureAuditEvent.mockRejectedValue(Object.assign(new Error('down'), { statusCode: 503, data: { code: 'DEPENDENCY_UNAVAILABLE' } }))
    const handler = (await import('../server/api/v1/auth/login.post')).default as any
    await expect(handler(makeEvent({ identifier: 'nouser', password: 'pw' }))).rejects.toMatchObject({ statusCode: 503, data: { code: 'DEPENDENCY_UNAVAILABLE' } })
  })

  it('audits invalid credentials and returns generic 401', async () => {
    const l = lease()
    const signOut = vi.fn().mockResolvedValue({})
    mocks.reserveAuthenticationAttempts.mockResolvedValue(l)
    mocks.createSupabaseServerClient.mockReturnValue({
      auth: { signInWithPassword: vi.fn().mockResolvedValue({ data: {}, error: { status: 400, message: 'bad' } }), signOut },
    })
    const handler = (await import('../server/api/v1/auth/login.post')).default as any
    await expect(handler(makeEvent({ identifier: 'a@b.com', password: 'pw' }))).rejects.toMatchObject({ statusCode: 401 })
    expect(mocks.writeLoginFailureAuditEvent).toHaveBeenCalledWith(expect.anything(), 'a@b.com', 'invalid_credentials')
  })

  it('audits inactive account (username path) and returns generic 401', async () => {
    const l = lease()
    mocks.reserveAuthenticationAttempts.mockResolvedValue(l)
    mocks.createSupabaseServiceClient.mockReturnValue({
      from: () => ({ select: () => ({ ilike: () => ({ maybeSingle: async () => ({ data: { email: 'a@b.com', is_active: false }, error: null }) }) }) }),
    })
    const handler = (await import('../server/api/v1/auth/login.post')).default as any
    await expect(handler(makeEvent({ identifier: 'alice', password: 'pw' }))).rejects.toMatchObject({ statusCode: 401 })
    expect(mocks.writeLoginFailureAuditEvent).toHaveBeenCalledWith(expect.anything(), 'alice', 'inactive_account')
  })

  it('identity resolution failure: signs out local, audits, returns 401', async () => {
    const l = lease()
    const signOut = vi.fn().mockResolvedValue({})
    mocks.reserveAuthenticationAttempts.mockResolvedValue(l)
    mocks.createSupabaseServerClient.mockReturnValue({
      auth: {
        signInWithPassword: vi.fn().mockResolvedValue({ data: { session: { access_token: 'x' }, user: { id: 'u1' } }, error: null }),
        signOut,
      },
    })
    mocks.requireIdentity.mockRejectedValue(new Error('no identity'))
    const handler = (await import('../server/api/v1/auth/login.post')).default as any
    await expect(handler(makeEvent({ identifier: 'a@b.com', password: 'pw' }))).rejects.toMatchObject({ statusCode: 401 })
    expect(signOut).toHaveBeenCalledWith({ scope: 'local' })
    expect(mocks.writeLoginFailureAuditEvent).toHaveBeenCalledWith(expect.anything(), 'a@b.com', 'identity_unresolved')
  })

  it('successful auth but audit write fails: signs out local, releases lease, returns 503', async () => {
    const l = lease()
    const signOut = vi.fn().mockResolvedValue({})
    mocks.reserveAuthenticationAttempts.mockResolvedValue(l)
    mocks.createSupabaseServerClient.mockReturnValue({
      auth: {
        signInWithPassword: vi.fn().mockResolvedValue({ data: { session: { access_token: 'x' }, user: { id: 'u1' } }, error: null }),
        signOut,
        mfa: { getAuthenticatorAssuranceLevel: vi.fn(), listFactors: vi.fn() },
      },
    })
    mocks.requireIdentity.mockResolvedValue({ id: 'app1', is_super_admin: false, is_first_login: false })
    mocks.writeAuthAuditEvent.mockRejectedValue(Object.assign(new Error('audit down'), { statusCode: 503, data: { code: 'DEPENDENCY_UNAVAILABLE' } }))
    const handler = (await import('../server/api/v1/auth/login.post')).default as any
    await expect(handler(makeEvent({ identifier: 'a@b.com', password: 'pw' }))).rejects.toMatchObject({ statusCode: 503, data: { code: 'DEPENDENCY_UNAVAILABLE' } })
    expect(signOut).toHaveBeenCalledWith({ scope: 'local' })
    expect(l.release).toHaveBeenCalled()
  })

  it('successful auth + audit success returns session summary', async () => {
    const l = lease()
    const signOut = vi.fn().mockResolvedValue({})
    mocks.reserveAuthenticationAttempts.mockResolvedValue(l)
    mocks.createSupabaseServerClient.mockReturnValue({
      auth: {
        signInWithPassword: vi.fn().mockResolvedValue({ data: { session: { access_token: 'x' }, user: { id: 'u1' } }, error: null }),
        signOut,
        mfa: { getAuthenticatorAssuranceLevel: vi.fn(), listFactors: vi.fn() },
      },
    })
    mocks.requireIdentity.mockResolvedValue({ id: 'app1', is_super_admin: false, is_first_login: false })
    mocks.writeAuthAuditEvent.mockResolvedValue(undefined)
    const handler = (await import('../server/api/v1/auth/login.post')).default as any
    const res = await handler(makeEvent({ identifier: 'a@b.com', password: 'pw' }))
    expect(res.success).toBe(true)
    expect(mocks.writeAuthAuditEvent).toHaveBeenCalled()
    expect(l.release).toHaveBeenCalled()
  })
})
