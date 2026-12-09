import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  requireIdentity: vi.fn(),
  requirePermission: vi.fn(),
  requireCsrf: vi.fn(),
  updateUserProfile: vi.fn(),
}))

vi.mock('../server/utils/identity', () => ({ requireIdentity: mocks.requireIdentity }))
vi.mock('../server/utils/rbac', () => ({ requirePermission: mocks.requirePermission }))
vi.mock('../server/utils/auth-contract', () => ({
  requireCsrf: mocks.requireCsrf,
  fail: (_event: any, statusCode: number, code: string, message: string) => {
    const error: any = new Error(message)
    error.statusCode = statusCode
    error.data = { error: { code, message } }
    throw error
  },
}))
vi.mock('../server/utils/profile-update', () => ({ updateUserProfile: mocks.updateUserProfile }))

const identity = { id: 'a1000000-0000-0000-0000-000000000001', role_name: 'FACILITY_ADMIN' }

function installGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: any) => handler)
  vi.stubGlobal('getRouterParam', (event: any, key: string) => event.params?.[key])
  vi.stubGlobal('readBody', async (event: any) => event.body)
}

describe('user profile PATCH routes', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.requireIdentity.mockResolvedValue(identity)
    mocks.requirePermission.mockReturnValue(undefined)
    mocks.requireCsrf.mockReturnValue(undefined)
    mocks.updateUserProfile.mockResolvedValue({ success: true, data: { id: identity.id } })
  })

  afterEach(() => vi.unstubAllGlobals())

  it('self profile route requires profile.update and CSRF before mutation', async () => {
    const handler = (await import('../server/api/v1/users/me.patch')).default as any
    const event = { body: { full_name: 'Updated' }, context: {} }
    const result = await handler(event)

    expect(mocks.requirePermission).toHaveBeenCalledWith(identity, 'profile.update')
    expect(mocks.requireCsrf).toHaveBeenCalledWith(event)
    expect(mocks.updateUserProfile).toHaveBeenCalledWith(event, identity, identity.id, event.body)
    expect(result.success).toBe(true)
  })

  it('admin profile route requires user.update and CSRF', async () => {
    const admin = { ...identity, id: 'a1000000-0000-0000-0000-000000000005', role_name: 'PLATFORM_ADMIN', is_super_admin: true }
    mocks.requireIdentity.mockResolvedValue(admin)
    const targetId = 'a1000000-0000-0000-0000-000000000001'
    const handler = (await import('../server/api/v1/users/[id].patch')).default as any
    const event = { params: { id: targetId }, body: { phone: '+622100000001' }, context: {} }
    await handler(event)

    expect(mocks.requirePermission).toHaveBeenCalledWith(admin, 'user.update')
    expect(mocks.requireCsrf).toHaveBeenCalledWith(event)
    expect(mocks.updateUserProfile).toHaveBeenCalledWith(event, admin, targetId, event.body)
  })

  it('admin route rejects self-target to preserve the dedicated self-profile contract', async () => {
    const handler = (await import('../server/api/v1/users/[id].patch')).default as any
    await expect(handler({
      params: { id: identity.id },
      body: { full_name: 'Updated' },
      context: {},
    })).rejects.toMatchObject({ statusCode: 403, data: { error: { code: 'FORBIDDEN' } } })

    expect(mocks.updateUserProfile).not.toHaveBeenCalled()
  })
})
