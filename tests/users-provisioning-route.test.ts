import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  requireIdentity: vi.fn(),
  requirePermission: vi.fn(),
  requireCsrf: vi.fn(),
  requireSuperAdmin: vi.fn(),
  provisionUserAccount: vi.fn(),
}))

vi.mock('../server/utils/identity', () => ({ requireIdentity: mocks.requireIdentity }))
vi.mock('../server/utils/rbac', () => ({
  requirePermission: mocks.requirePermission,
  requireSuperAdmin: mocks.requireSuperAdmin,
}))
vi.mock('../server/utils/auth-contract', () => ({
  requireCsrf: mocks.requireCsrf,
  fail: (_event: any, statusCode: number, code: string, message: string, details?: unknown) => {
    const error: any = new Error(message)
    error.statusCode = statusCode
    error.data = { error: { code, message, ...(details === undefined ? {} : { details }) } }
    throw error
  },
}))
vi.mock('../server/utils/user-provisioning-service', () => ({
  provisionUserAccount: mocks.provisionUserAccount,
}))

const identity = {
  id: 'a1000000-0000-0000-0000-000000000005',
  role_name: 'PLATFORM_ADMIN',
  is_super_admin: false,
}
const body = {
  username: 'UAT-FA-010',
  full_name: 'UAT Facility Admin 10',
  email: 'uat-fa-010@ihss.test',
  phone: '+622100000010',
  role_name: 'FACILITY_ADMIN',
  facility_id: '20000000-0000-0000-0000-000000000001',
}

function installGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: any) => handler)
  vi.stubGlobal('readBody', async (event: any) => event.body)
  vi.stubGlobal('getHeader', (event: any, name: string) => event.headers?.[name.toLowerCase()])
}

describe('POST /api/v1/users', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.requireIdentity.mockResolvedValue(identity)
    mocks.requirePermission.mockReturnValue(undefined)
    mocks.requireCsrf.mockReturnValue(undefined)
    mocks.requireSuperAdmin.mockReturnValue(undefined)
    mocks.provisionUserAccount.mockResolvedValue({ success: true, data: { id: 'created-user-id' } })
  })

  afterEach(() => vi.unstubAllGlobals())

  it('requires user.create permission and CSRF before provisioning', async () => {
    const handler = (await import('../server/api/v1/users/index.post')).default as any
    const event = {
      body,
      headers: { 'idempotency-key': 'create-user-key-001' },
      context: {},
    }
    const response = await handler(event)

    expect(mocks.requirePermission).toHaveBeenCalledWith(identity, 'user.create')
    expect(mocks.requireCsrf).toHaveBeenCalledWith(event)
    expect(mocks.provisionUserAccount).toHaveBeenCalledWith(
      event,
      identity,
      expect.objectContaining({
        username: 'UAT-FA-010',
        email: 'uat-fa-010@ihss.test',
        role_name: 'FACILITY_ADMIN',
      }),
      'create-user-key-001',
    )
    expect(response.data.id).toBe('created-user-id')
  })

  it('requires Idempotency-Key and does not attempt provisioning without it', async () => {
    const handler = (await import('../server/api/v1/users/index.post')).default as any
    await expect(handler({ body, headers: {}, context: {} }))
      .rejects.toMatchObject({ statusCode: 400, data: { error: { code: 'VALIDATION_ERROR' } } })
    expect(mocks.provisionUserAccount).not.toHaveBeenCalled()
  })

  it('requires super-admin authority when creating another Platform Admin', async () => {
    const handler = (await import('../server/api/v1/users/index.post')).default as any
    const platformAdminBody = { ...body, role_name: 'PLATFORM_ADMIN', facility_id: undefined }
    const event = {
      body: platformAdminBody,
      headers: { 'idempotency-key': 'create-user-key-002' },
      context: {},
    }
    await handler(event)
    expect(mocks.requireSuperAdmin).toHaveBeenCalledWith(identity)
    expect(mocks.provisionUserAccount).toHaveBeenCalledOnce()
  })

  it('rejects malformed role scope before calling the provisioning saga', async () => {
    const handler = (await import('../server/api/v1/users/index.post')).default as any
    const event = {
      body: { ...body, role_name: 'KEMENKES' },
      headers: { 'idempotency-key': 'create-user-key-003' },
      context: {},
    }
    await expect(handler(event))
      .rejects.toMatchObject({ statusCode: 400, data: { error: { code: 'VALIDATION_ERROR' } } })
    expect(mocks.provisionUserAccount).not.toHaveBeenCalled()
  })
})
