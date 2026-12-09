import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({ identity: vi.fn(), permission: vi.fn(), client: vi.fn() }))
vi.mock('../server/utils/identity', () => ({ requireIdentity: mocks.identity }))
vi.mock('../server/utils/rbac', () => ({ requirePermission: mocks.permission }))
vi.mock('../server/utils/supabase', () => ({ createSupabaseServerClient: mocks.client }))
vi.mock('../server/utils/auth-contract', () => ({
  meta: () => ({ request_id: 'request', timestamp: 'now' }),
  fail: (_event: unknown, statusCode: number, code: string) => { throw Object.assign(new Error(code), { statusCode, code }) },
}))

function builder(result: unknown) {
  const request: any = {}
  for (const name of ['select', 'order', 'range', 'eq', 'or', 'in']) request[name] = vi.fn(() => request)
  request.then = (resolve: any, reject: any) => Promise.resolve(result).then(resolve, reject)
  return request
}

describe.each([
  ['facilities', () => import('../server/api/v1/facilities/index.get'), { is_active: 'true', sort: '-facility_code', q: 'clinic' }],
  ['regions', () => import('../server/api/v1/regions/index.get'), { province_code: '32', city_code: '3201', q: 'Bandung' }],
] as const)('GET /api/v1/%s', (table, load, query) => {
  beforeEach(() => {
    vi.clearAllMocks()
    vi.stubGlobal('defineEventHandler', (handler: any) => handler)
    vi.stubGlobal('getQuery', (event: any) => event.query)
    vi.stubGlobal('setResponseStatus', vi.fn())
    mocks.identity.mockResolvedValue({ id: 'caller' })
  })
  afterEach(() => vi.unstubAllGlobals())

  it('requires permission and uses caller client with bounded pagination and filters', async () => {
    const request = builder({ data: [{ id: 'visible' }], count: 26, error: null })
    const from = vi.fn(() => request)
    mocks.client.mockReturnValue({ from })
    const handler = (await load()).default as any
    const event = { query: { ...query, page: '2' } }
    const response = await handler(event)
    expect(mocks.permission).toHaveBeenCalledWith({ id: 'caller' }, 'reference.read')
    expect(mocks.client).toHaveBeenCalledWith(event)
    expect(from).toHaveBeenCalledWith(table)
    expect(request.range).toHaveBeenCalledWith(25, 49)
    expect(request.or).toHaveBeenCalledOnce()
    expect(response.meta.pagination).toEqual({ page: 2, page_size: 25, total: 26, total_pages: 2 })
    expect(response.data).toEqual([{ id: 'visible' }])
  })

  it('supports a bounded selected-facility ID lookup', async () => {
    const request = builder({ data: [{ id: '11111111-1111-4111-8111-111111111111' }], count: 1, error: null })
    mocks.client.mockReturnValue({ from: () => request })
    const handler = (await import('../server/api/v1/facilities/index.get')).default as any
    const ids = [
      '11111111-1111-4111-8111-111111111111',
      '22222222-2222-4222-8222-222222222222',
    ]
    const response = await handler({ query: { ids: ids.join(','), page: '1', page_size: '100' } })
    expect(request.in).toHaveBeenCalledWith('id', ids)
    expect(response.data).toHaveLength(1)
  })

  it('rejects invalid, repeated and over-limit facility ID lookups before querying', async () => {
    const handler = (await import('../server/api/v1/facilities/index.get')).default as any
    const validId = '11111111-1111-4111-8111-111111111111'
    const tooMany = Array.from({ length: 101 }, (_, index) => `${String(index + 1).padStart(8, '0')}-1111-4111-8111-111111111111`).join(',')
    for (const ids of ['not-a-uuid', `${validId},${validId}`, tooMany]) {
      await expect(handler({ query: { ids } })).rejects.toMatchObject({ statusCode: 400, code: 'VALIDATION_ERROR' })
    }
    expect(mocks.client).not.toHaveBeenCalled()
  })

  it('rejects repeated, unknown, unsafe and unbounded filters before querying', async () => {
    const handler = (await load()).default as any
    for (const invalid of [{ q: ['a', 'b'] }, { extra: 'x' }, { q: 'x),id.eq.1' }, { page_size: '101' }, { page: '0' }]) {
      await expect(handler({ query: invalid })).rejects.toMatchObject({ statusCode: 400, code: 'VALIDATION_ERROR' })
    }
    expect(mocks.client).not.toHaveBeenCalled()
  })

  it('does not query without permission and hides dependency errors', async () => {
    const handler = (await load()).default as any
    mocks.permission.mockImplementationOnce(() => { throw Object.assign(new Error('forbidden'), { statusCode: 403 }) })
    await expect(handler({ query: {} })).rejects.toMatchObject({ statusCode: 403 })
    expect(mocks.client).not.toHaveBeenCalled()
    mocks.client.mockReturnValue({ from: () => builder({ error: { message: 'secret' } }) })
    await expect(handler({ query: {} })).rejects.toMatchObject({ statusCode: 503, code: 'DEPENDENCY_UNAVAILABLE' })
  })
})
