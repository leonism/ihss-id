import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  createSupabaseServerClient: vi.fn(),
  requireIdentity: vi.fn(),
  ok: vi.fn((_event: unknown, data: unknown) => ({ success: true, data })),
  fail: vi.fn((_event: unknown, statusCode: number, code: string, message: string) => {
    const error = Object.assign(new Error(message), {
      statusCode,
      data: { error: { code, message } },
    })
    throw error
  }),
  setHeader: vi.fn(),
  readBody: vi.fn(),
}))

vi.mock('../server/utils/supabase', () => ({
  createSupabaseServerClient: mocks.createSupabaseServerClient,
}))
vi.mock('../server/utils/identity', () => ({
  requireIdentity: mocks.requireIdentity,
}))
vi.mock('../server/utils/auth-contract', () => ({
  ok: mocks.ok,
  fail: mocks.fail,
}))

function installGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: (event: any) => unknown) => handler)
  vi.stubGlobal('readBody', mocks.readBody)
  vi.stubGlobal('setHeader', mocks.setHeader)
}

function mockSupabase(options: { verifyError?: boolean; exchangeError?: boolean } = {}) {
  const signOut = vi.fn().mockResolvedValue({ error: null })
  const verifyOtp = vi.fn().mockResolvedValue(options.verifyError
    ? { data: { user: null, session: null }, error: new Error('invalid token') }
    : {
        data: {
          user: { id: 'auth-user-001' },
          session: { access_token: 'synthetic-access-token' },
        },
        error: null,
      })
  const setSession = vi.fn().mockResolvedValue(options.exchangeError
    ? { data: { user: null, session: null }, error: new Error('invalid token pair') }
    : {
        data: {
          user: { id: 'auth-user-002' },
          session: { access_token: 'synthetic-access-token' },
        },
        error: null,
      })
  const client = { auth: { verifyOtp, setSession, signOut } }
  mocks.createSupabaseServerClient.mockReturnValue(client)
  return { client, verifyOtp, exchangeCodeForSession, signOut }
}

describe('POST /api/v1/auth/invite/accept', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.readBody.mockImplementation(async (event: any) => event.body)
    mocks.requireIdentity.mockResolvedValue({
      id: 'app-user-001',
      is_first_login: true,
      is_super_admin: false,
    })
  })

  afterEach(() => vi.unstubAllGlobals())

  it('verifies an invitation token on the server and accepts only an active application identity', async () => {
    const { verifyOtp, setSession } = mockSupabase()
    const handler = (await import('../server/api/v1/auth/invite/accept.post')).default as any
    const event = { body: { token_hash: 'synthetic-invite-proof' }, context: {} }
    const result = await handler(event)

    expect(verifyOtp).toHaveBeenCalledWith({
      token_hash: 'synthetic-invite-proof',
      type: 'invite',
    })
    expect(setSession).not.toHaveBeenCalled()
    expect(mocks.requireIdentity).toHaveBeenCalledWith(event, {
      allowFirstLogin: true,
      allowMfaPending: true,
      supabase: expect.any(Object),
      authUserId: 'auth-user-001',
    })
    expect(mocks.setHeader).toHaveBeenCalledWith(event, 'Cache-Control', 'private, no-store, max-age=0')
    expect(result).toEqual({
      success: true,
      data: { accepted: true, is_first_login: true },
    })
  })

  it('accepts the default invite redirect token pair and stores it with the server cookie adapter', async () => {
    const { verifyOtp, setSession } = mockSupabase()
    const handler = (await import('../server/api/v1/auth/invite/accept.post')).default as any
    const event = {
      body: { access_token: 'synthetic-access-token', refresh_token: 'synthetic-refresh-token' },
      context: {},
    }

    await handler(event)

    expect(setSession).toHaveBeenCalledWith({
      access_token: 'synthetic-access-token',
      refresh_token: 'synthetic-refresh-token',
    })
    expect(verifyOtp).not.toHaveBeenCalled()
    expect(mocks.requireIdentity).toHaveBeenCalledWith(event, expect.objectContaining({
      authUserId: 'auth-user-002',
    }))
  })

  it('rejects missing, duplicate, oversized or unsupported invitation proof', async () => {
    const handler = (await import('../server/api/v1/auth/invite/accept.post')).default as any
    for (const body of [
      {},
      { token_hash: 'token', code: 'code' },
      { token_hash: 'x'.repeat(513) },
      { token_hash: 'token', access_token: 'access', refresh_token: 'refresh' },
      { access_token: 'access' },
      { token_hash: 'token', type: 'recovery' },
    ]) {
      await expect(handler({ body, context: {} }))
        .rejects.toMatchObject({ statusCode: 400, data: { error: { code: 'VALIDATION_ERROR' } } })
    }
    expect(mocks.createSupabaseServerClient).not.toHaveBeenCalled()
  })

  it('rejects expired or invalid invitation proof', async () => {
    const { verifyOtp } = mockSupabase({ verifyError: true })
    const handler = (await import('../server/api/v1/auth/invite/accept.post')).default as any

    await expect(handler({ body: { token_hash: 'expired-proof' }, context: {} }))
      .rejects.toMatchObject({ statusCode: 400, data: { error: { code: 'VALIDATION_ERROR' } } })
    expect(verifyOtp).toHaveBeenCalledOnce()
    expect(mocks.requireIdentity).not.toHaveBeenCalled()
  })

  it('signs out locally when the Auth identity has no valid IHSS profile', async () => {
    const { signOut } = mockSupabase()
    mocks.requireIdentity.mockRejectedValue(new Error('no application profile'))
    const handler = (await import('../server/api/v1/auth/invite/accept.post')).default as any

    await expect(handler({ body: { token_hash: 'unlinked-proof' }, context: {} }))
      .rejects.toMatchObject({ statusCode: 403, data: { error: { code: 'FORBIDDEN' } } })
    expect(signOut).toHaveBeenCalledWith({ scope: 'local' })
  })
})
