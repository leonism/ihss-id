import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { createPageHarness, flush } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/reference-data/facilities/[id].vue')

describe('facility detail screen', () => {
  beforeEach(() => {
    document.body.innerHTML = ''
  })

  it('loads and renders scoped facility details', async () => {
    const row = {
      id: 'facility-1',
      facility_code: 'PKM-001',
      name: 'Puskesmas Melati',
      facility_type: 'PUSKESMAS',
      region_id: 'region-1',
      address: 'Jl. Melati',
      phone: null,
      email: null,
      aspak_code: 'ASPAK-001',
      is_active: true,
      region: { province_name: 'JAWA BARAT', city_name: 'KOTA BANDUNG' },
    }
    const fetch = vi.fn().mockResolvedValue({ data: row })
    const route = ref({ params: { id: 'facility-1' } })
    const { root } = mount({ session: ref(null), fetch, route })
    await flush()

    expect(fetch).toHaveBeenCalledWith('/api/v1/facilities/facility-1', { retry: 0 })
    expect(root.textContent).toContain('Puskesmas Melati')
    expect(root.textContent).toContain('ASPAK-001')
    expect(root.textContent).toContain('KOTA BANDUNG')
  })

  it('does not reveal whether a facility exists outside the caller scope', async () => {
    const fetch = vi.fn().mockRejectedValue({ statusCode: 404 })
    const route = ref({ params: { id: 'facility-hidden' } })
    const { root } = mount({ session: ref(null), fetch, route })
    await flush()
    expect(root.textContent).toContain('outside your access scope')
    expect(root.textContent).not.toContain('facility-hidden')
  })
})
