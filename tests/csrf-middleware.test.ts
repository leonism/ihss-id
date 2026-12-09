import { afterEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  requireCsrfToken: vi.fn(),
  requireSameOrigin: vi.fn(),
  setCsrfCookie: vi.fn(),
  getRequestURL: vi.fn(),
}))

vi.mock('../server/utils/auth-contract', () => ({
  requireCsrfToken: mocks.requireCsrfToken,
  requireSameOrigin: mocks.requireSameOrigin,
  setCsrfCookie: mocks.setCsrfCookie,
}))

function installGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: (event: any) => unknown) => handler)
  vi.stubGlobal('getRequestURL', mocks.getRequestURL)
}

describe('global CSRF middleware', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('keeps invite acceptance exempt from double-submit CSRF but still enforces Origin', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.getRequestURL.mockReturnValue({ pathname: '/api/v1/auth/invite/accept' })

    const middleware = (await import('../server/middleware/csrf')).default as any
    const event = { method: 'POST' }
    middleware(event)

    expect(mocks.setCsrfCookie).toHaveBeenCalledWith(event)
    expect(mocks.requireSameOrigin).toHaveBeenCalledWith(event)
    expect(mocks.requireCsrfToken).not.toHaveBeenCalled()
  })

  it('continues requiring the CSRF double-submit token for ordinary unsafe routes', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.getRequestURL.mockReturnValue({ pathname: '/api/v1/users/me' })

    const middleware = (await import('../server/middleware/csrf')).default as any
    const event = { method: 'PATCH' }
    middleware(event)

    expect(mocks.requireSameOrigin).toHaveBeenCalledWith(event)
    expect(mocks.requireCsrfToken).toHaveBeenCalledWith(event)
  })

  it('does not require Origin or CSRF tokens for safe methods', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.getRequestURL.mockReturnValue({ pathname: '/api/v1/auth/invite/accept' })

    const middleware = (await import('../server/middleware/csrf')).default as any
    middleware({ method: 'GET' })

    expect(mocks.requireSameOrigin).not.toHaveBeenCalled()
    expect(mocks.requireCsrfToken).not.toHaveBeenCalled()
  })
})
