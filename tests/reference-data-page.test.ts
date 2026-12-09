import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { clickText, createPageHarness, flush, setValue } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/reference-data/index.vue')

const region = {
  id: 'region-1',
  province_name: 'JAWA BARAT',
  province_code: '32',
  city_name: 'KOTA BANDUNG',
  city_code: '3273',
  district_name: null,
  district_code: null,
}
const facility = {
  id: 'facility-1',
  facility_code: 'PKM-001',
  name: 'Puskesmas Melati',
  facility_type: 'PUSKESMAS',
  region_id: 'region-1',
  is_active: true,
  region: { province_name: 'JAWA BARAT', city_name: 'KOTA BANDUNG' },
}
const category = {
  id: 'category-1',
  category_name: 'Diagnostik',
  description: 'Peralatan diagnostik',
  maintenance_interval_days: 180,
  default_maintenance_type: 'Overhaul',
}
const response = (data: unknown[], page = 1, totalPages = 1, total = data.length) => ({
  data,
  meta: { pagination: { page, page_size: 25, total, total_pages: totalPages } },
})

function session(permissions = ['reference.read']) {
  return ref({ user: { role_name: 'PLATFORM_ADMIN' }, permissions })
}

async function mountReference(fetch: ReturnType<typeof vi.fn>, permissions?: string[]) {
  const mounted = mount({ session: session(permissions), fetch })
  await flush()
  return mounted
}

describe('reference data read-only screen', () => {
  beforeEach(() => {
    document.body.innerHTML = ''
  })

  it('loads regions by page and clearly disclaims incomplete national coverage', async () => {
    const fetch = vi.fn().mockResolvedValue(response([region], 1, 2, 26))
    const { root } = await mountReference(fetch)

    expect(fetch).toHaveBeenCalledWith('/api/v1/regions', { query: { page: 1, page_size: 25 }, retry: 0 })
    expect(root.textContent).toContain('KOTA BANDUNG')
    expect(root.textContent).toContain('does not claim national completeness')
    expect(root.querySelector('#reference-next-page')).not.toBeNull()
    await clickText(root, 'Next')
    expect(fetch).toHaveBeenLastCalledWith('/api/v1/regions', { query: { page: 2, page_size: 25 }, retry: 0 })
  })

  it('loads scoped facilities with a detail link and loads categories through their own endpoint', async () => {
    const fetch = vi.fn(async (url: string) => {
      if (url === '/api/v1/regions') return response([region])
      if (url === '/api/v1/facilities') return response([facility])
      if (url === '/api/v1/equipment-categories') return response([category])
      throw new Error('unexpected request')
    })
    const { root } = await mountReference(fetch)

    await clickText(root, 'Facilities')
    expect(root.textContent).toContain('Puskesmas Melati')
    expect(root.textContent).toContain('KOTA BANDUNG')
    expect(root.querySelector('a[href="/reference-data/facilities/facility-1"]')).not.toBeNull()

    await clickText(root, 'Equipment Categories')
    expect(root.textContent).toContain('Diagnostik')
    expect(root.textContent).toContain('180 hari / days')
    expect(fetch).toHaveBeenCalledWith('/api/v1/equipment-categories', { query: { page: 1, page_size: 25 }, retry: 0 })
  })

  it('keeps previously loaded rows and identifies stale data after a failed refresh', async () => {
    const fetch = vi.fn()
      .mockResolvedValueOnce(response([region]))
      .mockRejectedValueOnce({ statusCode: 503, data: { meta: { request_id: 'req-ref-1' } } })
    const { root } = await mountReference(fetch)

    expect(root.textContent).toContain('KOTA BANDUNG')
    await clickText(root, 'Refresh')
    expect(root.textContent).toContain('KOTA BANDUNG')
    expect(root.textContent).toContain('may be stale')
    expect(root.textContent).toContain('req-ref-1')
  })

  it('does not fetch reference data without the reference.read permission', async () => {
    const fetch = vi.fn()
    const { root } = await mountReference(fetch, [])
    expect(fetch).not.toHaveBeenCalled()
    expect(root.textContent).toContain('do not have permission to view reference data')
  })

  it('searches the active dataset and resets pagination', async () => {
    const fetch = vi.fn().mockResolvedValue(response([category], 1, 1, 1))
    const { root } = await mountReference(fetch)
    await clickText(root, 'Equipment Categories')
    await setValue(root, '#reference-search', 'Diagnostik')
    await clickText(root, 'Search')
    expect(fetch).toHaveBeenLastCalledWith('/api/v1/equipment-categories', {
      query: { page: 1, page_size: 25, q: 'Diagnostik' },
      retry: 0,
    })
  })
})
