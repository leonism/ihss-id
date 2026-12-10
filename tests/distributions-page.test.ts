import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { clickText, createPageHarness, flush } from './support/page-harness'

const { mount: mountList } = createPageHarness('/app/pages/distributions/index.vue')
const { mount: mountDetail } = createPageHarness('/app/pages/distributions/[id].vue')
const distributionId = 'd0000000-0000-0000-0000-000000000003'
const distribution = {
  id: distributionId,
  batch_code: 'BATCH-UAT-003',
  resi_number: 'RESI-UAT-003',
  carrier: 'JNE',
  facility_id: '20000000-0000-0000-0000-000000000001',
  dispatch_date: '2026-12-01',
  estimated_delivery_date: '2026-12-12',
  actual_delivery_date: null,
  status: 'ON_DELIVERY',
  receiver_name: null,
  receiver_jabatan: null,
  receiver_phone: null,
  receiver_email: null,
  receiver_notes: null,
  receipt_object_path: null,
  updated_at: '2026-12-09T10:00:00.000Z',
  facility: { name: 'Puskesmas Bandung 1', facility_code: 'PSKMS-UAT-001', address: 'Jl. Uji 1' },
  distribution_items: [{
    id: 'd2000000-0000-0000-0000-000000000003',
    equipment: {
      id: 'a0000000-0000-0000-0000-000000000014',
      product_code: 'OXIM-003',
      serial_number: 'OXIM-UAT-003',
      product_name: 'Pulse Oximeter',
      status: 'ON_DELIVERY',
      category: { category_name: 'Monitoring' },
    },
  }],
}
const listResponse = {
  data: [{
    id: distributionId,
    batch_code: 'BATCH-UAT-003',
    resi_number: 'RESI-UAT-003',
    carrier: 'JNE',
    dispatch_date: '2026-12-01',
    estimated_delivery_date: '2026-12-12',
    actual_delivery_date: null,
    status: 'ON_DELIVERY',
    facility: { name: 'Puskesmas Bandung 1', facility_code: 'PSKMS-UAT-001' },
  }],
  meta: { pagination: { page: 1, page_size: 25, total: 1, total_pages: 1 } },
}

describe('distribution pages', () => {
  beforeEach(() => { document.body.innerHTML = '' })

  it('loads a scoped distribution list and links to the batch detail', async () => {
    const fetch = vi.fn().mockResolvedValue(listResponse)
    const { root } = mountList({
      session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['distribution.read'] }),
      fetch,
    })
    await flush()
    expect(fetch).toHaveBeenCalledWith('/api/v1/distributions', {
      query: { page: 1, page_size: 25, sort: '-dispatch_date' },
      retry: 0,
    })
    expect(root.textContent).toContain('BATCH-UAT-003')
    expect(root.textContent).toContain('Puskesmas Bandung 1')
    expect(root.querySelector('a[href="/distributions/' + distributionId + '"]')).not.toBeNull()
  })

  it('preserves the last successful list and marks it stale after refresh failure', async () => {
    const fetch = vi.fn().mockResolvedValueOnce(listResponse).mockRejectedValueOnce({ statusCode: 503 })
    const { root } = mountList({
      session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['distribution.read'] }),
      fetch,
    })
    await flush()
    await clickText(root, 'Refresh')
    expect(root.textContent).toContain('BATCH-UAT-003')
    expect(root.textContent).toContain('may be stale')
  })

  it('does not fetch the distribution list without distribution.read', async () => {
    const fetch = vi.fn()
    const { root } = mountList({
      session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: [] }),
      fetch,
    })
    await flush()
    expect(fetch).not.toHaveBeenCalled()
    expect(root.textContent).toContain('do not have permission to view distributions')
  })

  it('loads shipment detail and renders the equipment linked to its batch', async () => {
    const fetch = vi.fn().mockResolvedValue({ data: distribution })
    const { root } = mountDetail({
      session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['distribution.read'] }),
      fetch,
      route: ref({ params: { id: distributionId } }),
    })
    await flush()
    expect(fetch).toHaveBeenCalledWith('/api/v1/distributions/' + distributionId, { retry: 0 })
    expect(root.textContent).toContain('BATCH-UAT-003')
    expect(root.textContent).toContain('Pulse Oximeter')
    expect(root.textContent).toContain('OXIM-UAT-003')
  })
})
