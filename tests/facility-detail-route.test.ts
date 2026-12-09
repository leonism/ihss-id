import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({ identity: vi.fn(), permission: vi.fn(), client: vi.fn() }))
vi.mock('../server/utils/identity', () => ({ requireIdentity: mocks.identity }))
vi.mock('../server/utils/rbac', () => ({ requirePermission: mocks.permission }))
vi.mock('../server/utils/supabase', () => ({ createSupabaseServerClient: mocks.client }))
vi.mock('../server/utils/auth-contract', () => ({
  ok: (_event: unknown, data: unknown) => ({ success: true, data, meta: { request_id: 'request', timestamp: 'now' } }),
  fail: (_event: unknown, statusCode: number, code: string) => { throw Object.assign(new Error(code), { statusCode, code }) },
}))

function builder(result: unknown) {
  const request: any = {}
  for (const name of ['select', 'eq']) request[name] = vi.fn(() => request)
  request.maybeSingle = vi.fn(async () => result)
  return request
}

describe('GET /api/v1/facilities/:id', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    vi.stubGlobal('defineEventHandler', (handler: any) => handler)
    vi.stubGlobal('getRouterParam', (event: any, name: string) => event.params?.[name])
    mocks.identity.mockResolvedValue({ id: 'caller' })
  })
  afterEach(() => vi.unstubAllGlobals())

  const facilityId = '11111111-1111-4111-8111-111111111111'

  it('requires reference.read and returns the facility through caller JWT/RLS with region summary', async () => {
    const row = { id: facilityId, name: 'Puskesmas Melati', region: { province_name: 'JAWA BARAT', city_name: 'KOTA BANDUNG' } }
    const request = builder({ data: row, error: null })
    const from = vi.fn(() => request)
    mocks.client.mockReturnValue({ from })
    const handler = (await import('../server/api/v1/facilities/[id].get')).default as any
    const event = { params: { id: facilityId } }
    const response = await handler(event)

    expect(mocks.permission).toHaveBeenCalledWith({ id: 'caller' }, 'reference.read')
    expect(mocks.client).toHaveBeenCalledWith(event)
    expect(from).toHaveBeenCalledWith('facilities')
    expect(request.eq).toHaveBeenCalledWith('id', facilityId)
    expect(request.select.mock.calls[0][0]).toContain('region:regions!facilities_region_id_fkey')
    expect(response.data).toEqual(row)
  })

  it('rejects malformed identifiers before querying', async () => {
    const handler = (await import('../server/api/v1/facilities/[id].get')).default as any
    await expect(handler({ params: { id: 'not-a-uuid' } })).rejects.toMatchObject({ statusCode: 400, code: 'VALIDATION_ERROR' })
    expect(mocks.client).not.toHaveBeenCalled()
  })

  it('returns the same not-found response for missing and RLS-hidden facilities', async () => {
    const handler = (await import('../server/api/v1/facilities/[id].get')).default as any
    mocks.client.mockReturnValue({ from: () => builder({ data: null, error: null }) })
    await expect(handler({ params: { id: facilityId } })).rejects.toMatchObject({ statusCode: 404, code: 'NOT_FOUND' })
  })

  it('hides database errors behind a dependency error', async () => {
    const handler = (await import('../server/api/v1/facilities/[id].get')).default as any
    mocks.client.mockReturnValue({ from: () => builder({ data: null, error: { message: 'private database detail' } }) })
    await expect(handler({ params: { id: facilityId } })).rejects.toMatchObject({ statusCode: 503, code: 'DEPENDENCY_UNAVAILABLE' })
  })
})
