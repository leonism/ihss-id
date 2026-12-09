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
})
