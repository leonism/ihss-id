import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { createPageHarness, flush, setValue, clickText, okResponse } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/admin/users/[id].vue')

const facility = { id: 'f1', name: 'Puskesmas Melati', facility_code: 'PKM-01', is_active: true }
const facility2 = { id: 'f2', name: 'Puskesmas Anggrek', facility_code: 'PKM-02', is_active: true }
const region = { id: 'r1', province_code: '32', province_name: 'Jawa Barat', city_name: 'Kota Bandung', district_name: null }

function baseUser(overrides: Record<string, unknown> = {}) {
  return {
    id: 'u1',
    username: 'facility.admin',
    full_name: 'Facility Admin',
    email: 'admin@example.test',
    phone: null,
    role: { id: 'role-1', name: 'FACILITY_ADMIN', display_name: 'Facility Admin' },
    facility_id: 'f1',
    region_id: null,
    is_active: true,
    is_first_login: false,
    is_super_admin: false,
    last_login_at: null,
    created_at: '2026-12-01T00:00:00.000Z',
    updated_at: '2026-12-02T00:00:00.000Z',
    jurisdictions: [],
    facility_assignments: [],
    ...overrides,
  }
}

function rawResponse(data: unknown, etag = '"1"') {
  return { _data: okResponse(data), headers: { get: (name: string) => name.toLowerCase() === 'etag' ? etag : null } }
}

function permissionSession(permissions: string[], overrides: Record<string, unknown> = {}) {
  return ref({
    user: { id: 'admin-1', role_name: 'PLATFORM_ADMIN', is_super_admin: false, ...overrides },
    permissions,
  })
}

const allPermissions = ['user.read', 'user.update', 'user.role.assign', 'user.scope.assign', 'user.deactivate']

/**
 * @param state.user current server copy
 * @param state.handlers overrides per method/path suffix
 */
function createFetch(state: {
  user?: any
  etag?: string
  handlers?: Record<string, (init: any) => any>
} = {}) {
  const current = state.user ?? baseUser()
  let etag = state.etag ?? '"1"'
  const fetch = vi.fn(async (url: string, init: any = {}) => {
    if (url === '/api/v1/facilities') {
      const page = Number(init.query?.page || 1)
      const data = init.query?.ids ? [facility] : page === 2 ? [facility2] : [facility]
      return { data, meta: { pagination: { page, page_size: Number(init.query?.page_size || 100), total: 51, total_pages: 2 } } }
    }
    if (url === '/api/v1/regions') {
      return { data: [region], meta: { pagination: { page: 1, page_size: 100, total: 1, total_pages: 1 } } }
    }
    throw new Error(`unexpected fetch ${url}`)
  })
  ;(fetch as any).raw = vi.fn(async (url: string, init: any = {}) => {
    const method = init.method || 'GET'
    const handler = state.handlers?.[`${method} ${url}`]
    if (handler) return handler(init)
    if (method === 'GET' && url === '/api/v1/users/u1') return rawResponse(current, etag)
    return rawResponse(current, etag)
  })
  return {
    fetch,
    raw: (fetch as any).raw,
    get etag() { return etag },
    set etag(value: string) { etag = value },
  }
}

async function mountPage(fetch: any, permissions = allPermissions, overrides: Record<string, unknown> = {}) {
  const mounted = mount({
    session: permissionSession(permissions, overrides),
    fetch,
    route: ref({ params: { id: 'u1' } }),
  })
  await flush()
  return mounted
}

function rawCalls(fetch: any): Array<[string, any]> {
  return (fetch as any).raw.mock.calls
}

describe('user detail page', () => {
  beforeEach(() => {
    document.body.innerHTML = ''
  })

  it('selects a facility from a later page while retaining the current selection label', async () => {
    const { fetch } = createFetch()
    const { root } = await mountPage(fetch)

    const before = root.querySelector('#admin-facility') as HTMLSelectElement
    expect(before.querySelector('option[value="f1"]')).not.toBeNull()
    await setValue(root, '#facility-search', 'PKM-02')
    root.querySelector('#detail-facility-next')?.dispatchEvent(new Event('click', { bubbles: true }))
    await flush()

    const refreshedPicker = root.querySelector('#admin-facility') as HTMLSelectElement
    expect(refreshedPicker.querySelector('option[value="f1"]')).not.toBeNull()
    expect(refreshedPicker.querySelector('option[value="f2"]')).not.toBeNull()
    expect(fetch.mock.calls.some(([url, init]: [string, any]) =>
      url === '/api/v1/facilities' && init?.query?.page === 2 && init?.query?.q === 'PKM-02')).toBe(true)
  })

  it('loads the profile and its ETag through the caller-scoped endpoint', async () => {
    const { fetch } = createFetch()
    const { root } = await mountPage(fetch)

    expect(root.textContent).toContain('Facility Admin')
    expect(root.textContent).toContain('facility.admin')
    expect(root.textContent).toContain('admin@example.test')
    expect(root.textContent).toContain('Fasilitas / Facility')
    expect(rawCalls(fetch)[0][0]).toBe('/api/v1/users/u1')
  })

  it('sends only the allowlisted profile fields with ETag and CSRF', async () => {
    let patchCount = 0
    const { fetch } = createFetch({
      handlers: {
        'PATCH /api/v1/users/u1': () => {
          patchCount++
          return rawResponse(baseUser({ full_name: 'Facility Admin Baru', phone: '+62 812 0000' }), '"2"')
        },
      },
    })
    const { root } = await mountPage(fetch)

    await setValue(root, '#profile-full-name', 'Facility Admin Baru')
    await setValue(root, '#profile-phone', '+62 812 0000')
    root.querySelectorAll('form')[0].dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
    await flush()

    expect(patchCount).toBe(1)
    const call = rawCalls(fetch).find(([, init]) => init.method === 'PATCH')!
    expect(call[1]).toMatchObject({
      method: 'PATCH',
      retry: 0,
      headers: { 'If-Match': '"1"', 'x-csrf-token': 'csrf-token' },
      body: { full_name: 'Facility Admin Baru', phone: '+62 812 0000' },
    })
    expect(call[1].body).not.toHaveProperty('email')
    expect(call[1].body).not.toHaveProperty('role_name')
    expect(root.textContent).toContain('Profil berhasil diperbarui')
  })

  it('shows the server state on a profile conflict and sends nothing until reapply', async () => {
    let patchCount = 0
    let conflict = true
    const serverUser = baseUser({ full_name: 'Server Name', phone: '0812' })
    const fetch = vi.fn(async (url: string, init: any = {}) => {
      if (url === '/api/v1/facilities') {
        const page = Number(init.query?.page || 1)
        const data = init.query?.ids ? [facility] : page === 2 ? [facility2] : [facility]
        return { data, meta: { pagination: { page, page_size: Number(init.query?.page_size || 100), total: 51, total_pages: 2 } } }
      }
      if (url === '/api/v1/regions') {
        return { data: [region], meta: { pagination: { page: 1, page_size: 100, total: 1, total_pages: 1 } } }
      }
      throw new Error(`unexpected fetch ${url}`)
    })
    ;(fetch as any).raw = vi.fn(async (url: string, init: any = {}) => {
      if (init.method === 'PATCH') {
        patchCount++
        if (conflict) {
          throw Object.assign(new Error('conflict'), {
            statusCode: 409,
            data: { error: { code: 'CONFLICT', message: 'Version mismatch' }, meta: { request_id: 'req-1' } },
          })
        }
        return rawResponse(baseUser({ full_name: 'Local Name' }), '"3"')
      }
      if (url === '/api/v1/users/u1') {
        return conflict ? rawResponse(baseUser(), '"1"') : rawResponse(serverUser, '"2"')
      }
      throw new Error(`unexpected raw ${url}`)
    })
    const { root } = await mountPage(fetch)

    await setValue(root, '#profile-full-name', 'Local Name')
    root.querySelectorAll('form')[0].dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
    await flush()

    expect(patchCount).toBe(1)
    expect(root.textContent).toContain('Data di server telah berubah')
    expect(root.textContent).toContain('Server')
    expect(root.textContent).toContain('Local Name')
    expect(patchCount).toBe(1)

    conflict = false
    await clickText(root, 'Muat ulang data server')
    expect((root.querySelector('#profile-full-name') as HTMLInputElement).value).toBe('Local Name')
    expect(patchCount).toBe(1)
    root.querySelectorAll('form')[0].dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
    await flush()
    expect(patchCount).toBe(2)
    const patches = (fetch as any).raw.mock.calls.filter(([, init]: [string, any]) => init?.method === 'PATCH')
    expect(patches.at(-1)![1].headers['If-Match']).toBe('"2"')
  })

  it('replaces role and scope atomically when the role shape changes', async () => {
    const { fetch } = createFetch({
      handlers: {
        'PUT /api/v1/users/u1/scope': () => rawResponse(baseUser({
          role: { id: 'role-2', name: 'KEMENKES', display_name: 'Kemenkes' },
          facility_id: null,
        }), '"2"'),
      },
    })
    const { root } = await mountPage(fetch)

    await setValue(root, '#admin-role', 'KEMENKES')
    await setValue(root, '#admin-reason', 'Pindah ke kementerian')
    root.querySelectorAll('form')[1].dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
    await flush()

    const call = rawCalls(fetch).find(([url]) => url.endsWith('/scope'))!
    expect(call[1]).toMatchObject({
      method: 'PUT',
      retry: 0,
      headers: { 'If-Match': '"1"', 'x-csrf-token': 'csrf-token' },
      body: {
        role_name: 'KEMENKES',
        facility_id: null,
        region_id: null,
        jurisdictions: [],
        assignment_facility_ids: [],
        reason: 'Pindah ke kementerian',
      },
    })
    expect(scopeRoleForm(root)).toBe(true)
  })

  it('uses the role endpoint for a role-only change with an unchanged scope shape', async () => {
    const { fetch } = createFetch({
      user: baseUser({ role: { id: 'role-9', name: 'PLATFORM_ADMIN', display_name: 'Platform Admin' }, facility_id: null }),
      handlers: {
        'PUT /api/v1/users/u1/role': () => rawResponse(baseUser({ role: { id: 'role-2', name: 'KEMENKES', display_name: 'Kemenkes' } }), '"2"'),
      },
    })
    const { root } = await mountPage(fetch, allPermissions, { is_super_admin: true })

    await setValue(root, '#admin-role', 'KEMENKES')
    await setValue(root, '#admin-reason', 'Rotasi peran nasional')
    root.querySelectorAll('form')[1].dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
    await flush()

    const call = rawCalls(fetch).find(([url]) => url.endsWith('/role'))!
    expect(call[1].body).toEqual({ role_name: 'KEMENKES', reason: 'Rotasi peran nasional' })
    expect(rawCalls(fetch).some(([url]) => url.endsWith('/scope'))).toBe(false)
  })

  it('requires an 8 to 500 character reason before any role change', async () => {
    const { fetch } = createFetch()
    const { root } = await mountPage(fetch)

    await setValue(root, '#admin-role', 'KEMENKES')
    await setValue(root, '#admin-reason', 'short')
    root.querySelectorAll('form')[1].dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
    await flush()

    expect(root.textContent).toContain('8–500')
    expect(rawCalls(fetch).some(([, init]) => init.method === 'PUT')).toBe(false)
  })

  it('blocks self role, scope, profile, and lifecycle changes', async () => {
    const { fetch } = createFetch()
    const { root } = await mountPage(fetch, allPermissions, { id: 'u1' })

    expect(root.querySelector('#profile-full-name')).toBeNull()
    expect(root.querySelector('#admin-role')).toBeNull()
    expect([...root.querySelectorAll('button')].some(button => button.textContent?.includes('Nonaktifkan akun'))).toBe(false)
    expect(root.textContent).toContain('tidak dapat mengubah peran atau cakupan akun sendiri')
    expect(root.textContent).toContain('tidak dapat menonaktifkan akun sendiri')
  })

  it('does not offer Platform Admin to a non-super-admin', async () => {
    const { fetch } = createFetch()
    const { root } = await mountPage(fetch, allPermissions, { is_super_admin: false })

    const option = [...root.querySelectorAll('#admin-role option')]
      .find(item => (item as HTMLOptionElement).value === 'PLATFORM_ADMIN') as HTMLOptionElement
    expect(option.disabled).toBe(true)
  })

  it('confirms deactivation with a mandatory reason and explains the Auth session limit', async () => {
    let deactivateBody: any = null
    const { fetch } = createFetch({
      handlers: {
        'POST /api/v1/users/u1/deactivate': (init) => {
          deactivateBody = init.body
          return rawResponse(baseUser({ is_active: false }), '"2"')
        },
      },
    })
    const { root } = await mountPage(fetch)

    expect(root.textContent).toContain('tidak mencabut atau menghapus sesi/JWT Supabase Auth')
    await clickText(root, 'Nonaktifkan akun')
    expect(root.textContent).toContain('Konfirmasi penonaktifan')

    await clickText(root, 'Ya, nonaktifkan')
    expect(root.textContent).toContain('Alasan wajib diisi 8–500')
    expect(rawCalls(fetch).some(([, init]) => init.method === 'POST')).toBe(false)

    await setValue(root, '#lifecycle-reason', 'Karyawan berhenti')
    await clickText(root, 'Ya, nonaktifkan')

    expect(deactivateBody).toEqual({ reason: 'Karyawan berhenti' })
    const call = rawCalls(fetch).find(([url]) => url.endsWith('/deactivate'))!
    expect(call[1].headers).toMatchObject({ 'If-Match': '"1"', 'x-csrf-token': 'csrf-token' })
    expect(root.textContent).toContain('Akun dinonaktifkan untuk akses aplikasi IHSS')
  })

  it('surfaces a last-super-admin conflict without optimistic state changes', async () => {
    const { fetch } = createFetch({
      handlers: {
        'POST /api/v1/users/u1/deactivate': () => {
          throw Object.assign(new Error('last super admin'), {
            statusCode: 409,
            data: { error: { code: 'CONFLICT', message: 'Super admin terakhir tidak dapat dinonaktifkan.' } },
          })
        },
      },
    })
    const { root } = await mountPage(fetch)

    await clickText(root, 'Nonaktifkan akun')
    await setValue(root, '#lifecycle-reason', 'Uji perlindungan super-admin')
    await clickText(root, 'Ya, nonaktifkan')

    expect(root.textContent).toContain('Data di server telah berubah')
    expect(root.textContent).toContain('Aktif / Active')
  })

  it('shows forbidden and never loads a profile without user.read', async () => {
    const { fetch } = createFetch()
    const { root } = await mountPage(fetch, ['profile.update'])

    expect(root.textContent).toContain('Anda tidak memiliki akses ke halaman ini')
    expect(rawCalls(fetch)).toHaveLength(0)
  })

  it('allows retry after an offline load and clears the offline state on success', async () => {
    let online = false
    const { fetch } = createFetch({ handlers: {
      'GET /api/v1/users/u1': () => {
        if (!online) throw new TypeError('Failed to fetch')
        return rawResponse(baseUser())
      },
    } })
    const { root } = await mountPage(fetch)
    const retry = [...root.querySelectorAll('button')].find(button => button.textContent?.includes('Coba lagi'))!
    expect(retry.disabled).toBe(false)
    online = true
    await clickText(root, 'Coba lagi')
    expect(root.textContent).toContain('facility.admin')
    expect((root.querySelector('button[type="submit"]') as HTMLButtonElement).disabled).toBe(false)
  })

  it('offers a reload after a scope conflict when fetching the latest user fails', async () => {
    let gets = 0
    const { fetch } = createFetch({ handlers: {
      'GET /api/v1/users/u1': () => {
        gets++
        if (gets === 2) throw new TypeError('Failed to fetch')
        return rawResponse(baseUser(), gets > 2 ? '"2"' : '"1"')
      },
      'PUT /api/v1/users/u1/scope': () => {
        throw Object.assign(new Error('conflict'), { statusCode: 409 })
      },
    } })
    const { root } = await mountPage(fetch)
    await setValue(root, '#admin-role', 'KEMENKES')
    await setValue(root, '#admin-reason', 'Pindah ke kementerian')
    root.querySelectorAll('form')[1].dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
    await flush()
    expect(root.textContent).toContain('Data di server telah berubah')
    expect([...root.querySelectorAll('button')].find(button => button.textContent?.includes('Simpan peran dan cakupan'))?.disabled).toBe(true)
    await clickText(root, 'Muat ulang data server')
    expect((root.querySelector('#admin-role') as HTMLSelectElement).value).toBe('KEMENKES')
    expect([...root.querySelectorAll('button')].find(button => button.textContent?.includes('Simpan peran dan cakupan'))?.disabled).toBe(false)
  })

  it('renders a not-found state for a 404 user id', async () => {
    const { fetch } = createFetch()
    ;(fetch as any).raw.mockRejectedValue(Object.assign(new Error('not found'), {
      statusCode: 404,
      data: { error: { code: 'NOT_FOUND' } },
    }))
    const { root } = await mountPage(fetch)

    expect(root.textContent).toContain('Pengguna tidak ditemukan')
  })
})

function scopeRoleForm(root: HTMLElement) {
  return Boolean(root.querySelector('#admin-role'))
}
