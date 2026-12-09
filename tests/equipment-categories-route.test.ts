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
  for (const name of ['select', 'order', 'range', 'or']) request[name] = vi.fn(() => request)
  request.then = (resolve: any, reject: any) => Promise.resolve(result).then(resolve, reject)
  return request
}

describe('GET /api/v1/equipment-categories', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    vi.stubGlobal('defineEventHandler', (handler: any) => handler)
    vi.stubGlobal('getQuery', (event: any) => event.query)
    mocks.identity.mockResolvedValue({ id: 'caller' })
  })
  afterEach(() => vi.unstubAllGlobals())

  it('requires reference.read and returns a bounded stable page through the caller session', async () => {
    const rows = [{ id: 'category-1', category_name: 'Diagnostik', maintenance_interval_days: 180 }]
    const request = builder({ data: rows, count: 26, error: null })
    mocks.client.mockReturnValue({ from: vi.fn(() => request) })
    const handler = (await import('../server/api/v1/equipment-categories/index.get')).default as any
    const event = { query: { q: 'Diagnostik', page: '2' } }
    const response = await handler(event)

    expect(mocks.permission).toHaveBeenCalledWith({ id: 'caller' }, 'reference.read')
    expect(mocks.client).toHaveBeenCalledWith(event)
    expect(request.select).toHaveBeenCalledWith(
      'id, category_name, description, maintenance_interval_days, default_maintenance_type',
      { count: 'exact' },
    )
    expect(request.range).toHaveBeenCalledWith(25, 49)
    expect(request.or).toHaveBeenCalledWith('category_name.ilike.%Diagnostik%,description.ilike.%Diagnostik%')
    expect(response.data).toEqual(rows)
    expect(response.meta.pagination).toEqual({ page: 2, page_size: 25, total: 26, total_pages: 2 })
  })

  it('rejects unknown, repeated, unsafe and unbounded query parameters before reading', async () => {
    const handler = (await import('../server/api/v1/equipment-categories/index.get')).default as any
    for (const query of [
      { unknown: 'x' },
      { q: ['a', 'b'] },
      { q: 'x),id.eq.1' },
      { page: '0' },
      { page_size: '101' },
    ]) {
      await expect(handler({ query })).rejects.toMatchObject({ statusCode: 400, code: 'VALIDATION_ERROR' })
    }
    expect(mocks.client).not.toHaveBeenCalled()
  })

  it('does not query when permission fails and hides database failure details', async () => {
    const handler = (await import('../server/api/v1/equipment-categories/index.get')).default as any
    mocks.permission.mockImplementationOnce(() => { throw Object.assign(new Error('forbidden'), { statusCode: 403 }) })
    await expect(handler({ query: {} })).rejects.toMatchObject({ statusCode: 403 })
    expect(mocks.client).not.toHaveBeenCalled()

    mocks.client.mockReturnValue({ from: () => builder({ error: { message: 'sensitive sql detail' } }) })
    await expect(handler({ query: {} })).rejects.toMatchObject({ statusCode: 503, code: 'DEPENDENCY_UNAVAILABLE' })
  })
})
