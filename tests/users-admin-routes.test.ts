import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  requireIdentity: vi.fn(),
  requirePermission: vi.fn(),
  requireCsrf: vi.fn(),
  fail: vi.fn((_event: unknown, status: number, code: string, message: string) => {
    throw Object.assign(new Error(message), { statusCode: status, data: { error: { code } } })
  }),
  assignUserRole: vi.fn(),
  parseRoleMutation: vi.fn(),
  updateUserScope: vi.fn(),
  parseScopeMutation: vi.fn(),
  setUserActiveState: vi.fn(),
  parseLifecycleReason: vi.fn(),
  raiseUserAdminValidationError: vi.fn((event: unknown, error: unknown) => { throw error }),
}))

vi.mock('../server/utils/identity', () => ({ requireIdentity: mocks.requireIdentity }))
vi.mock('../server/utils/rbac', () => ({ requirePermission: mocks.requirePermission }))
vi.mock('../server/utils/auth-contract', () => ({
  requireCsrf: mocks.requireCsrf,
  fail: mocks.fail,
}))
vi.mock('../server/utils/user-admin', () => ({
  assignUserRole: mocks.assignUserRole,
  parseRoleMutation: mocks.parseRoleMutation,
  updateUserScope: mocks.updateUserScope,
  parseScopeMutation: mocks.parseScopeMutation,
  setUserActiveState: mocks.setUserActiveState,
  parseLifecycleReason: mocks.parseLifecycleReason,
  raiseUserAdminValidationError: mocks.raiseUserAdminValidationError,
}))

const ID = 'a1000000-0000-0000-0000-000000000001'
const identity = { id: 'a1000000-0000-0000-0000-000000000005', role_name: 'PLATFORM_ADMIN', is_super_admin: true }

function installGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: (event: any) => unknown) => handler)
  vi.stubGlobal('getRouterParam', (_event: unknown, name: string) => name === 'id' ? ID : undefined)
  vi.stubGlobal('readBody', vi.fn().mockResolvedValue({ reason: 'Approved administrative change' }))
}

describe('user administration routes', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.requireIdentity.mockResolvedValue(identity)
    mocks.parseRoleMutation.mockReturnValue({ role_name: 'KEMENKES', reason: 'Approved role change' })
    mocks.parseScopeMutation.mockReturnValue({
      facility_id: null,
      region_id: null,
      jurisdictions: [],
      assignment_facility_ids: [],
      reason: 'Approved scope change',
    })
    mocks.parseLifecycleReason.mockReturnValue('Approved lifecycle change')
  })

  afterEach(() => vi.unstubAllGlobals())

  it('requires super-admin role permission, CSRF and validates role before assignment', async () => {
    const handler = (await import('../server/api/v1/users/[id]/role.put')).default as any
    await handler({ context: {} })

    expect(mocks.requirePermission).toHaveBeenCalledWith(identity, 'user.role.assign')
    expect(mocks.requireCsrf).toHaveBeenCalledOnce()
    expect(mocks.assignUserRole).toHaveBeenCalledWith(expect.any(Object), ID, {
      role_name: 'KEMENKES',
      reason: 'Approved role change',
    })
  })

  it('requires scope permission and blocks self-scope changes', async () => {
    mocks.requireIdentity.mockResolvedValue({ ...identity, id: ID })
    const handler = (await import('../server/api/v1/users/[id]/scope.put')).default as any

    await expect(handler({ context: {} })).rejects.toMatchObject({
      statusCode: 403,
      data: { error: { code: 'FORBIDDEN' } },
    })
    expect(mocks.requirePermission).toHaveBeenCalledWith({ ...identity, id: ID }, 'user.scope.assign')
    expect(mocks.updateUserScope).not.toHaveBeenCalled()
  })

  it('requires role assignment permission when scope submission also changes the role', async () => {
    mocks.parseScopeMutation.mockReturnValue({
      role_name: 'KEMENKES',
      facility_id: null,
      region_id: null,
      jurisdictions: [],
      assignment_facility_ids: [],
      reason: 'Approved scope and role change',
    })
    const handler = (await import('../server/api/v1/users/[id]/scope.put')).default as any
    await handler({ context: {} })

    expect(mocks.requirePermission).toHaveBeenNthCalledWith(1, identity, 'user.scope.assign')
    expect(mocks.requirePermission).toHaveBeenNthCalledWith(2, identity, 'user.role.assign')
    expect(mocks.updateUserScope).toHaveBeenCalledOnce()
  })

  it('uses user.deactivate permission for account deactivation', async () => {
    const handler = (await import('../server/api/v1/users/[id]/deactivate.post')).default as any
    await handler({ context: {} })

    expect(mocks.requirePermission).toHaveBeenCalledWith(identity, 'user.deactivate')
    expect(mocks.requireCsrf).toHaveBeenCalledOnce()
    expect(mocks.setUserActiveState).toHaveBeenCalledWith(expect.any(Object), ID, false, 'Approved lifecycle change')
  })

  it('uses user.update permission for account reactivation', async () => {
    const handler = (await import('../server/api/v1/users/[id]/reactivate.post')).default as any
    await handler({ context: {} })

    expect(mocks.requirePermission).toHaveBeenCalledWith(identity, 'user.update')
    expect(mocks.requireCsrf).toHaveBeenCalledOnce()
    expect(mocks.setUserActiveState).toHaveBeenCalledWith(expect.any(Object), ID, true, 'Approved lifecycle change')
  })
})
