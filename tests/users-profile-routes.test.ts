import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  requireIdentity: vi.fn(),
  requirePermission: vi.fn(),
  requireCsrf: vi.fn(),
  createSupabaseServerClient: vi.fn(),
}))

vi.mock('../server/utils/identity', () => ({ requireIdentity: mocks.requireIdentity }))
vi.mock('../server/utils/rbac', () => ({ requirePermission: mocks.requirePermission }))
vi.mock('../server/utils/auth-contract', () => ({
  requireCsrf: mocks.requireCsrf,
  ok: (_event: any, data: any) => ({ success: true, data }),
  fail: (_event: any, statusCode: number, code: string, message: string, details?: unknown) => {
    const error: any = new Error(message)
    error.statusCode = statusCode
    error.data = { error: { code, message, ...(details === undefined ? {} : { details }) } }
    throw error
  },
}))
vi.mock('../server/utils/supabase', () => ({
  createSupabaseServerClient: mocks.createSupabaseServerClient,
}))

const identity = { id: 'a1000000-0000-0000-0000-000000000001', role_name: 'FACILITY_ADMIN' }
const etag = '"2026-12-09T00:00:00+00:00"'

function query(result: any) {
  const builder: any = {}
  for (const method of ['select', 'eq', 'update']) builder[method] = vi.fn(() => builder)
  builder.maybeSingle = vi.fn().mockResolvedValue(result)
  return builder
}

function installGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: any) => handler)
  vi.stubGlobal('getRouterParam', (event: any, key: string) => event.params?.[key])
  vi.stubGlobal('readBody', async (event: any) => event.body)
  vi.stubGlobal('getHeader', (_event: any, name: string) => name.toLowerCase() === 'if-match' ? etag : undefined)
  vi.stubGlobal('setHeader', vi.fn())
}

function installCallerDatabase(targetId: string) {
  const currentQuery = query({ data: { id: targetId, updated_at: '2026-12-09T00:00:00+00:00' }, error: null })
  const updatedQuery = query({
    data: {
      id: targetId,
      username: 'UAT-FA-001',
      full_name: 'Updated profile',
      email: 'uat-fa-001@ihss.test',
      phone: '+622100000001',
      role_id: 'role-id',
      facility_id: null,
      region_id: null,
      is_active: true,
      is_first_login: false,
      is_super_admin: false,
      last_login_at: null,
      created_at: '2026-12-01T00:00:00+00:00',
      updated_at: '2026-12-09T00:01:00+00:00',
      roles: { role_name: 'FACILITY_ADMIN', display_name: 'Facility Admin' },
    },
    error: null,
  })
  const from = vi.fn().mockReturnValueOnce(currentQuery).mockReturnValueOnce(updatedQuery)
  mocks.createSupabaseServerClient.mockReturnValue({ from })
  return { from, updatedQuery }
}

describe('user profile PATCH routes', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.requireIdentity.mockResolvedValue(identity)
    mocks.requirePermission.mockReturnValue(undefined)
    mocks.requireCsrf.mockReturnValue(undefined)
  })

  afterEach(() => vi.unstubAllGlobals())

  it('self profile route requires profile.update and CSRF before updating through caller client', async () => {
    const db = installCallerDatabase(identity.id)
    const handler = (await import('../server/api/v1/users/me.patch')).default as any
    const event = { body: { full_name: 'Updated profile' }, context: {} }
    const result = await handler(event)

    expect(mocks.requirePermission).toHaveBeenCalledWith(identity, 'profile.update')
    expect(mocks.requireCsrf).toHaveBeenCalledWith(event)
    expect(mocks.createSupabaseServerClient).toHaveBeenCalledWith(event)
    expect(db.updatedQuery.update).toHaveBeenCalledWith({ full_name: 'Updated profile' })
    expect(result.data.id).toBe(identity.id)
  })

  it('admin profile route requires user.update and CSRF for another account', async () => {
    const admin = { ...identity, id: 'a1000000-0000-0000-0000-000000000005', role_name: 'PLATFORM_ADMIN', is_super_admin: true }
    mocks.requireIdentity.mockResolvedValue(admin)
    const targetId = 'a1000000-0000-0000-0000-000000000001'
    const db = installCallerDatabase(targetId)
    const handler = (await import('../server/api/v1/users/[id].patch')).default as any
    const event = { params: { id: targetId }, body: { phone: '+622100000001' }, context: {} }
    await handler(event)

    expect(mocks.requirePermission).toHaveBeenCalledWith(admin, 'user.update')
    expect(mocks.requireCsrf).toHaveBeenCalledWith(event)
    expect(db.updatedQuery.update).toHaveBeenCalledWith({ phone: '+622100000001' })
  })

  it('admin route rejects self-target to preserve the dedicated self-profile contract', async () => {
    const handler = (await import('../server/api/v1/users/[id].patch')).default as any
    await expect(handler({
      params: { id: identity.id },
      body: { full_name: 'Updated' },
      context: {},
    })).rejects.toMatchObject({ statusCode: 403, data: { error: { code: 'FORBIDDEN' } } })

    expect(mocks.createSupabaseServerClient).not.toHaveBeenCalled()
  })
})
