import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { clickText, createPageHarness, flush } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/dashboard.vue')
const dashboard = {
  data: {
    sections: {
      equipment: { total: 20, active: 8, under_maintenance: 2, downtime: 1 },
      maintenance: { pending: 6, overdue: 2 },
      tickets: { open: 3, sla_breached: 1 },
      distributions: { on_delivery: 2 },
      facilities: { active: 10 },
      notifications: { unread: 4 },
    },
  },
}
describe('operational dashboard page', () => {
  beforeEach(() => { document.body.innerHTML = '' })

  it('loads caller-scoped summary cards and leaves utilization unavailable', async () => {
    const fetch = vi.fn().mockResolvedValue(dashboard)
    const { root } = mount({
      session: ref({ user: { role_name: 'PLATFORM_ADMIN' }, permissions: ['dashboard.read'] }),
      fetch,
    })
    await flush()
    expect(fetch).toHaveBeenCalledWith('/api/v1/dashboard/summary', { retry: 0 })
    expect(root.textContent).toContain('Total peralatan / Total equipment')
    expect(root.textContent).toContain('20')
    expect(root.textContent).toContain('PM terlambat / Overdue PM')
    expect(root.textContent).toContain('Utilisasi layanan / Service utilization')
    expect(root.textContent).toContain('Belum tersedia')
  })

  it('does not fetch dashboard data without dashboard.read', async () => {
    const fetch = vi.fn()
    const { root } = mount({
      session: ref({ user: { role_name: 'FIELD_ENGINEER' }, permissions: [] }),
      fetch,
    })
    await flush()
    expect(fetch).not.toHaveBeenCalled()
    expect(root.textContent).toContain('tidak memiliki izin melihat dashboard')
  })

  it('preserves the last successful summary and identifies stale data after refresh failure', async () => {
    const fetch = vi.fn().mockResolvedValueOnce(dashboard).mockRejectedValueOnce({ statusCode: 503 })
    const { root } = mount({
      session: ref({ user: { role_name: 'PLATFORM_ADMIN' }, permissions: ['dashboard.read'] }),
      fetch,
    })
    await flush()
    await clickText(root, 'Refresh')
    expect(root.textContent).toContain('Total peralatan / Total equipment')
    expect(root.textContent).toContain('Menampilkan data terakhir yang berhasil dimuat')
  })
})
