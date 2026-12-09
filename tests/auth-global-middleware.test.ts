import { afterEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  useAuthSession: vi.fn(),
  fetchCurrentUser: vi.fn(),
  navigateTo: vi.fn(),
}))

function installGlobals() {
  vi.stubGlobal('defineNuxtRouteMiddleware', (handler: (to: any) => unknown) => handler)
  vi.stubGlobal('useAuthSession', mocks.useAuthSession)
  vi.stubGlobal('fetchCurrentUser', mocks.fetchCurrentUser)
  vi.stubGlobal('navigateTo', mocks.navigateTo)
}

describe('authentication route middleware', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('allows an unauthenticated invitee to reach the server-side auth callback', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.useAuthSession.mockReturnValue({ value: null })
    mocks.fetchCurrentUser.mockResolvedValue(null)

    const middleware = (await import('../app/middleware/auth.global')).default as any
    await middleware({ path: '/auth/callback' })

    expect(mocks.fetchCurrentUser).toHaveBeenCalledOnce()
    expect(mocks.navigateTo).not.toHaveBeenCalled()
  })

  it('still redirects unauthenticated users from protected routes', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.useAuthSession.mockReturnValue({ value: null })
    mocks.fetchCurrentUser.mockResolvedValue(null)

    const middleware = (await import('../app/middleware/auth.global')).default as any
    await middleware({ path: '/admin/users' })

    expect(mocks.navigateTo).toHaveBeenCalledWith('/login')
  })

  it('redirects authenticated users without user.read away from the admin routes', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.useAuthSession.mockReturnValue({
      value: {
        user: { id: 'u1', is_super_admin: false },
        permissions: ['auth.session', 'profile.update'],
        is_first_login: false,
        mfa_required: false,
      },
    })

    const middleware = (await import('../app/middleware/auth.global')).default as any
    await middleware({ path: '/admin/users/11111111-1111-4111-8111-111111111111' })

    expect(mocks.navigateTo).toHaveBeenCalledWith('/dashboard')
  })

  it('allows user.read holders into the admin routes', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.useAuthSession.mockReturnValue({
      value: {
        user: { id: 'u1', is_super_admin: false },
        permissions: ['auth.session', 'user.read'],
        is_first_login: false,
        mfa_required: false,
      },
    })

    const middleware = (await import('../app/middleware/auth.global')).default as any
    await middleware({ path: '/admin/users' })

    expect(mocks.navigateTo).not.toHaveBeenCalled()
  })

  it('keeps MFA and first-login redirects ahead of the admin guard', async () => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.useAuthSession.mockReturnValue({
      value: {
        user: { id: 'u1', is_super_admin: true },
        permissions: ['auth.session'],
        is_first_login: true,
        mfa_required: true,
      },
    })

    const middleware = (await import('../app/middleware/auth.global')).default as any
    await middleware({ path: '/admin/users' })

    expect(mocks.navigateTo).toHaveBeenCalledWith('/change-password')
  })
})
