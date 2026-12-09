import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  requireIdentity: vi.fn(),
  requirePermission: vi.fn(),
  createSupabaseServerClient: vi.fn(),
  from: vi.fn(),
  builder: null as any,
}))

vi.mock('../server/utils/identity', () => ({ requireIdentity: mocks.requireIdentity }))
vi.mock('../server/utils/rbac', () => ({ requirePermission: mocks.requirePermission }))
vi.mock('../server/utils/supabase', () => ({ createSupabaseServerClient: mocks.createSupabaseServerClient }))
vi.mock('../server/utils/auth-contract', () => ({
  meta: () => ({ request_id: '11111111-1111-4111-8111-111111111111', timestamp: '2026-12-09T00:00:00.000Z' }),
  fail: (_event: any, statusCode: number, code: string, message: string, details?: unknown) => {
    const error: any = new Error(message)
    error.statusCode = statusCode
    error.data = { error: { code, message, ...(details === undefined ? {} : { details }) } }
    throw error
  },
}))

function makeBuilder(result: any) {
  const builder: any = {}
  for (const method of ['select', 'order', 'range', 'eq', 'or']) {
    builder[method] = vi.fn(() => builder)
  }
  builder.then = (resolve: any, reject: any) => Promise.resolve(result).then(resolve, reject)
  return builder
}

function stubGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: any) => handler)
  vi.stubGlobal('getQuery', (event: any) => event.query || {})
  vi.stubGlobal('setResponseStatus', vi.fn())
  vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
}

const identity = { id: '11111111-1111-4111-8111-111111111111', role_name: 'PLATFORM_ADMIN', is_super_admin: false }

describe('GET /api/v1/users', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    stubGlobals()
    mocks.requireIdentity.mockResolvedValue(identity)
    mocks.requirePermission.mockReturnValue(undefined)
  })

  afterEach(() => vi.unstubAllGlobals())

  it('uses caller-JWT reads and returns safe paginated profile DTOs', async () => {
    const builder = makeBuilder({
      data: [{
        id: '22222222-2222-4222-8222-222222222222',
        auth_user_id: 'must-not-be-selected',
        username: 'facility.admin',
        full_name: 'Facility Admin',
        email: 'admin@example.test',
        phone: null,
        role_id: '33333333-3333-4333-8333-333333333333',
        facility_id: null,
        region_id: null,
        is_active: true,
        is_first_login: false,
        is_super_admin: false,
        last_login_at: null,
        created_at: '2026-12-01T00:00:00.000Z',
        updated_at: '2026-12-02T00:00:00.000Z',
        roles: { role_name: 'FACILITY_ADMIN', display_name: 'Facility Admin' },
      }],
      count: 1,
      error: null,
    })
    const client = { from: vi.fn(() => builder) }
    mocks.createSupabaseServerClient.mockReturnValue(client)

    const handler = (await import('../server/api/v1/users/index.get')).default as any
    const result = await handler({ query: { page: '1', page_size: '25', is_active: 'true' }, context: {} })

    expect(mocks.requireIdentity).toHaveBeenCalled()
    expect(mocks.requirePermission).toHaveBeenCalledWith(identity, 'user.read')
    expect(mocks.createSupabaseServerClient).toHaveBeenCalled()
    expect(client.from).toHaveBeenCalledWith('users')
    expect(builder.select).toHaveBeenCalledWith(expect.not.stringContaining('auth_user_id'), { count: 'exact' })
    expect(result.data[0]).not.toHaveProperty('auth_user_id')
    expect(result.data[0]).toMatchObject({
      id: '22222222-2222-4222-8222-222222222222',
      username: 'facility.admin',
      role: { name: 'FACILITY_ADMIN' },
    })
    expect(result.meta.pagination).toEqual({ page: 1, page_size: 25, total: 1, total_pages: 1 })
  })

  it('rejects unknown filters before querying Supabase', async () => {
    const handler = (await import('../server/api/v1/users/index.get')).default as any
    await expect(handler({ query: { admin: 'true' }, context: {} })).rejects.toMatchObject({
      statusCode: 400,
      data: { error: { code: 'VALIDATION_ERROR' } },
    })
    expect(mocks.createSupabaseServerClient).not.toHaveBeenCalled()
  })

  it('enforces the user.read permission before touching profile data', async () => {
    mocks.requirePermission.mockImplementation(() => {
      throw Object.assign(new Error('forbidden'), { statusCode: 403 })
    })
    const handler = (await import('../server/api/v1/users/index.get')).default as any
    await expect(handler({ query: {}, context: {} })).rejects.toMatchObject({ statusCode: 403 })
    expect(mocks.createSupabaseServerClient).not.toHaveBeenCalled()
  })
})
