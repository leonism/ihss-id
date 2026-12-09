import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { createPageHarness, flush, setValue, clickText, submitForm, usersResponse } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/admin/users/index.vue')

const facility = { id: 'f1', name: 'Puskesmas Melati', facility_code: 'PKM-01' }
const region = { id: 'r1', province_code: '32', province_name: 'Jawa Barat', city_name: 'Kota Bandung', district_name: null }

const userRow = {
  id: 'u1',
  username: 'siti.aminah',
  full_name: 'Siti Aminah',
  email: 'siti@example.test',
  phone: null,
  role: { id: 'role-1', name: 'DINAS_KESEHATAN', display_name: 'Dinas Kesehatan' },
  facility: null,
  region: null,
  jurisdictions: [{ level: 'PROVINCE', province_code: '32', region_id: null }],
  facility_id: null,
  region_id: null,
  is_active: true,
  created_at: '2026-12-01T00:00:00.000Z',
  updated_at: '2026-12-02T00:00:00.000Z',
  last_login_at: null,
}

type FetchCall = [string, any]

function fetchMock(options: { users?: (url: string, init: any) => any; failUsers?: any } = {}) {
  return vi.fn(async (url: string, init?: any) => {
    if (url === '/api/v1/facilities') {
      return { data: [facility], meta: { pagination: { page: 1, page_size: 50, total: 1, total_pages: 1 } } }
    }
    if (url === '/api/v1/regions') {
      return { data: [region], meta: { pagination: { page: 1, page_size: 100, total: 1, total_pages: 1 } } }
    }
    if (options.failUsers) throw options.failUsers
    return options.users ? options.users(url, init) : usersResponse([userRow], 1, 1, 1)
  })
}

function session(permissions = ['user.read', 'user.create']) {
  return ref({ user: { id: 'admin-1', is_super_admin: true }, permissions })
}

async function mountDirectory(fetch = fetchMock(), permissions?: string[]) {
  const mounted = mount({ session: session(permissions), fetch })
  await flush()
  return { ...mounted, fetch }
}

describe('user directory page', () => {
  beforeEach(() => {
    document.body.innerHTML = ''
  })

  it('loads one server page plus paginated reference data with the strict query', async () => {
    const fetch = fetchMock()
    const { root } = await mountDirectory(fetch)

    const calls = fetch.mock.calls as FetchCall[]
    const usersCall = calls.find(([url]) => url === '/api/v1/users')!
    expect(usersCall[1]).toMatchObject({
      query: { page: 1, page_size: 25, sort: '-created_at' },
      retry: 0,
    })
    expect(calls.filter(([url]) => url === '/api/v1/facilities')[0][1]).toMatchObject({ query: { page: 1, page_size: 50 } })
    expect(calls.filter(([url]) => url === '/api/v1/regions')[0][1]).toMatchObject({ query: { page: 1, page_size: 100 } })

    expect(root.textContent).toContain('Siti Aminah')
    expect(root.textContent).toContain('siti.aminah')
    expect(root.textContent).toContain('Dinas Kesehatan')
    expect(root.textContent).toContain('Jawa Barat')
    expect(root.querySelector('a[href="/admin/users/u1"]')).not.toBeNull()
    expect(root.querySelector('a[href="/admin/users/new"]')).not.toBeNull()
    expect(root.querySelector('a[href="/admin/users/reconciliations"]')).not.toBeNull()
  })

  it('loads the complete region catalogue beyond twenty pages and searches facilities across pages', async () => {
    const facilityTwo = { id: 'f2', name: 'Puskesmas Anggrek', facility_code: 'PKM-02' }
    const fetch = vi.fn(async (url: string, init: any = {}) => {
      if (url === '/api/v1/users') return usersResponse([userRow], 1, 1, 1)
      if (url === '/api/v1/facilities') {
        const page = Number(init.query?.page || 1)
        return {
          data: page === 2 ? [facilityTwo] : [facility],
          meta: { pagination: { page, page_size: 50, total: 101, total_pages: 3 } },
        }
      }
      if (url === '/api/v1/regions') {
        const page = Number(init.query?.page || 1)
        return {
          data: [{ id: `r${page}`, province_code: String(page).padStart(2, '0'), province_name: `Provinsi ${page}`, city_name: `Kota ${page}` }],
          meta: { pagination: { page, page_size: 100, total: 2100, total_pages: 21 } },
        }
      }
      throw new Error(`unexpected fetch ${url}`)
    })
    const { root } = await mountDirectory(fetch)

    expect(fetch.mock.calls.filter(([url]) => url === '/api/v1/regions')).toHaveLength(21)
    expect(root.querySelector('#user-region option[value="r21"]')).not.toBeNull()

    await setValue(root, '#user-facility', 'f1')
    await setValue(root, '#user-facility-search', 'PKM-02')
    root.querySelector('#user-facility-next')?.dispatchEvent(new Event('click', { bubbles: true }))
    await flush()

    const facilitySelect = root.querySelector('#user-facility') as HTMLSelectElement
    expect(facilitySelect.querySelector('option[value="f2"]')).not.toBeNull()
    expect(facilitySelect.querySelector('option[value="f1"]')).not.toBeNull()
    expect(fetch.mock.calls.some(([url, init]: [string, any]) =>
      url === '/api/v1/facilities' && init?.query?.page === 2 && init?.query?.q === 'PKM-02')).toBe(true)
  })

  it('applies search, role, status, facility, region, sort, and page-size filters', async () => {
    const fetch = fetchMock()
    const { root } = await mountDirectory(fetch)

    await setValue(root, '#user-search', '  siti ')
    await setValue(root, '#user-role', 'DINAS_KESEHATAN')
    await setValue(root, '#user-status', 'false')
    await setValue(root, '#user-facility', 'f1')
    await setValue(root, '#user-region', 'r1')
    await setValue(root, '#user-sort', 'full_name')
    await setValue(root, '#user-page-size', '50')
    await submitForm(root)

    const latest = (fetch.mock.calls as FetchCall[]).filter(([url]) => url === '/api/v1/users').at(-1)!
    expect(latest[1].query).toEqual({
      q: 'siti',
      role: 'DINAS_KESEHATAN',
      is_active: 'false',
      facility_id: 'f1',
      region_id: 'r1',
      sort: 'full_name',
      page: 1,
      page_size: 50,
    })
    expect(root.textContent).toContain('Jawa Barat')
  })

  it('paginates on the server and never requests more than 100 rows', async () => {
    const fetch = fetchMock({
      users: (_url, init) => usersResponse([userRow], Number(init.query.page), 3, 60),
    })
    const { root } = await mountDirectory(fetch)

    root.querySelector('#user-next-page')?.dispatchEvent(new Event('click', { bubbles: true }))
    await flush()
    let latest = (fetch.mock.calls as FetchCall[]).filter(([url]) => url === '/api/v1/users').at(-1)!
    expect(latest[1].query.page).toBe(2)

    root.querySelector('#user-previous-page')?.dispatchEvent(new Event('click', { bubbles: true }))
    await flush()
    latest = (fetch.mock.calls as FetchCall[]).filter(([url]) => url === '/api/v1/users').at(-1)!
    expect(latest[1].query.page).toBe(1)

    await setValue(root, '#user-page-size', '100')
    latest = (fetch.mock.calls as FetchCall[]).filter(([url]) => url === '/api/v1/users').at(-1)!
    expect(latest[1].query.page_size).toBe(100)
    expect(latest[1].query.page).toBe(1)
    for (const [, init] of fetch.mock.calls as FetchCall[]) {
      expect(Number(init.query.page_size)).toBeLessThanOrEqual(100)
    }
  })

  it('distinguishes an empty directory from filters with no results and clears filters', async () => {
    let total = 0
    const fetch = fetchMock({ users: () => usersResponse([], 1, 0, total) })
    const { root } = await mountDirectory(fetch)

    expect(root.textContent).toContain('Belum ada data pengguna')
    expect(root.textContent).not.toContain('Tidak ada pengguna yang cocok')

    await setValue(root, '#user-search', 'nobody')
    total = 0
    await submitForm(root)
    expect(root.textContent).toContain('Tidak ada pengguna yang cocok')

    await clickText(root, 'Hapus filter')
    const latest = (fetch.mock.calls as FetchCall[]).filter(([url]) => url === '/api/v1/users').at(-1)!
    expect(latest[1].query).toEqual({ page: 1, page_size: 25, sort: '-created_at' })
    expect((root.querySelector('#user-search') as HTMLInputElement).value).toBe('')
  })

  it('retains rows after a failed refresh and marks them stale', async () => {
    let fail = false
    const fetch = fetchMock({
      users: () => {
        if (fail) throw Object.assign(new Error('down'), { statusCode: 503 })
        return usersResponse([userRow], 1, 1, 1)
      },
    })
    const { root } = await mountDirectory(fetch)
    expect(root.textContent).toContain('Siti Aminah')

    fail = true
    await clickText(root, 'Muat ulang')
    expect(root.textContent).toContain('Data tidak dapat dimuat')
    expect(root.textContent).toContain('Data mungkin sudah usang')
    expect(root.textContent).toContain('Siti Aminah')
  })

  it('shows forbidden without querying when user.read is missing', async () => {
    const fetch = fetchMock()
    const { root } = await mountDirectory(fetch, ['profile.update'])

    expect(root.textContent).toContain('Anda tidak memiliki akses ke halaman ini')
    expect(fetch).not.toHaveBeenCalled()
  })

  it('disables reference selectors when reference data is unavailable', async () => {
    const fetch = vi.fn(async (url: string) => {
      if (url === '/api/v1/users') return usersResponse([userRow], 1, 1, 1)
      throw Object.assign(new Error('reference down'), { statusCode: 503 })
    })
    const { root } = await mountDirectory(fetch)

    expect(root.textContent).toContain('Data referensi belum tersedia')
    expect((root.querySelector('#user-facility') as HTMLSelectElement).disabled).toBe(true)
    expect((root.querySelector('#user-region') as HTMLSelectElement).disabled).toBe(true)
  })
})
