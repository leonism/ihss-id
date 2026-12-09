import { describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { createPageHarness, flush } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/equipment/[id].vue')
const equipmentId = '40000000-0000-0000-0000-000000000001'
const categoryId = '30000000-0000-0000-0000-000000000001'

const equipment = {
  id: equipmentId,
  product_code: 'MON-001',
  serial_number: 'SN-001',
  product_name: 'Patient Monitor',
  category_id: categoryId,
  facility_id: null,
  status: 'PENDING_DELIVERY',
  aspak_registered: false,
  manufacturer: 'Vendor',
  manufacture_date: null,
  warranty_expiry: null,
  notes: null,
  updated_at: '2026-12-09T10:00:00.000Z',
  category: { category_name: 'Diagnostik', maintenance_interval_days: 180 },
  facility: null,
  status_history_summary: { total: 0, recent: [] },
}

const history = { data: [], meta: { pagination: { page: 1, page_size: 25, total: 0, total_pages: 0 } } }

describe('equipment detail page', () => {
  it('uses reference category names rather than asking users to enter UUIDs', async () => {
    const fetch = vi.fn(async (url: string) => {
      if (url === '/api/v1/equipment/' + equipmentId) return { data: equipment }
      if (url === '/api/v1/equipment-categories') {
        return { data: [
          { id: categoryId, category_name: 'Diagnostik' },
          { id: '30000000-0000-0000-0000-000000000002', category_name: 'Radiologi' },
        ] }
      }
      if (url.endsWith('/history')) return history
      throw new Error('Unexpected fetch: ' + url)
    })
    const route = ref({ params: { id: equipmentId } })
    const session = ref({ permissions: ['equipment.read', 'equipment.update', 'equipment.status.transition'] })
    const { root } = mount({ session, fetch, route })
    await flush()

    const select = root.querySelector('#equipment-category') as HTMLSelectElement
    expect(select).not.toBeNull()
    expect(select.disabled).toBe(false)
    expect(select.value).toBe(categoryId)
    expect([...select.options].map(option => option.textContent)).toContain('Radiologi')
    expect(root.textContent).not.toContain('Category ID')
  })

  it('keeps equipment details visible and disables category editing when references are unavailable', async () => {
    const fetch = vi.fn(async (url: string) => {
      if (url === '/api/v1/equipment/' + equipmentId) return { data: equipment }
      if (url === '/api/v1/equipment-categories') throw new Error('reference service unavailable')
      if (url.endsWith('/history')) return history
      throw new Error('Unexpected fetch: ' + url)
    })
    const route = ref({ params: { id: equipmentId } })
    const session = ref({ permissions: ['equipment.read', 'equipment.update'] })
    const { root } = mount({ session, fetch, route })
    await flush()

    const select = root.querySelector('#equipment-category') as HTMLSelectElement
    expect(root.textContent).toContain('Patient Monitor')
    expect(select.disabled).toBe(true)
    expect(select.value).toBe(categoryId)
    expect(root.textContent).toContain('Category options are unavailable')
  })
})
