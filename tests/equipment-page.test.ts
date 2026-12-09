import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { clickText, createPageHarness, flush } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/equipment/index.vue')
const equipment = {
  id: '40000000-0000-0000-0000-000000000001',
  product_code: 'MON-001',
  serial_number: 'SN-001',
  product_name: 'Patient Monitor',
  category_id: '30000000-0000-0000-0000-000000000001',
  facility_id: '20000000-0000-0000-0000-000000000001',
  status: 'PENDING_DELIVERY',
  manufacturer: 'Vendor',
  last_maintenance_at: null,
  created_at: '2026-12-09T10:00:00.000Z',
  category: { category_name: 'Diagnostik' },
  facility: { name: 'Puskesmas Bandung 1', facility_code: 'PSKMS-UAT-001' },
}
const response = { data: [equipment], meta: { pagination: { page: 1, page_size: 25, total: 1, total_pages: 1 } } }

describe('equipment registry page', () => {
  beforeEach(() => { document.body.innerHTML = '' })

  it('loads scoped equipment and renders the detail destination', async () => {
    const fetch = vi.fn().mockResolvedValue(response)
    const { root } = mount({ session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['equipment.read'] }), fetch })
    await flush()
    expect(fetch).toHaveBeenCalledWith('/api/v1/equipment', {
      query: { page: 1, page_size: 25, sort: '-created_at' },
      retry: 0,
    })
    expect(root.textContent).toContain('Patient Monitor')
    expect(root.textContent).toContain('SN-001')
    expect(root.querySelector('a[href="/equipment/40000000-0000-0000-0000-000000000001"]')).not.toBeNull()
  })

  it('shows a create action only when the session has equipment.create', async () => {
    const fetch = vi.fn().mockResolvedValue(response)
    const { root } = mount({ session: ref({ user: { role_name: 'PLATFORM_ADMIN' }, permissions: ['equipment.read', 'equipment.create'] }), fetch })
    await flush()
    expect(root.querySelector('a[href="/equipment/new"]')).not.toBeNull()
  })

  it('preserves rows and marks them stale after a failed refresh', async () => {
    const fetch = vi.fn().mockResolvedValueOnce(response).mockRejectedValueOnce({ statusCode: 503 })
    const { root } = mount({ session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['equipment.read'] }), fetch })
    await flush()
    expect(root.textContent).toContain('Patient Monitor')
    await clickText(root, 'Refresh')
    expect(root.textContent).toContain('Patient Monitor')
    expect(root.textContent).toContain('may be stale')
  })

  it('does not query when the permission is absent', async () => {
    const fetch = vi.fn()
    const { root } = mount({ session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: [] }), fetch })
    await flush()
    expect(fetch).not.toHaveBeenCalled()
    expect(root.textContent).toContain('do not have permission to view the equipment registry')
  })
})
