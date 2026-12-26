import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { clickText, createPageHarness, flush } from './support/page-harness'

const { mount } = createPageHarness('/app/pages/notifications/index.vue')
const notification = {
  id: 'b0000000-0000-0000-0000-000000000001',
  type: 'TICKET_CREATED',
  title: 'Tiket baru / New ticket',
  body: 'Tiket #20261226001 dibuat. / Ticket created.',
  reference_id: 'b0000000-0000-0000-0000-000000000002',
  reference_type: 'TICKET',
  is_read: false,
  created_at: '2026-12-26T01:00:00.000Z',
}
function response() {
  return {
    data: [{ ...notification }],
    meta: { pagination: { page: 1, page_size: 25, total: 1, total_pages: 1 }, unread_count: 1 },
  }
}

describe('notification center page', () => {
  beforeEach(() => { document.body.innerHTML = '' })

  it('loads scoped notifications and links to the referenced resource', async () => {
    const fetch = vi.fn().mockResolvedValue(response())
    const { root } = mount({
      session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['notification.read', 'notification.update'] }),
      fetch,
    })
    await flush()
    expect(fetch).toHaveBeenCalledWith('/api/v1/notifications', {
      query: { page: 1, page_size: 25 },
      retry: 0,
    })
    expect(root.textContent).toContain('Tiket baru / New ticket')
    expect(root.textContent).toContain('1 belum dibaca / unread')
    expect(root.querySelector('a[href="/tickets/b0000000-0000-0000-0000-000000000002"]')).not.toBeNull()
  })

  it('marks one notification read and updates the unread count', async () => {
    const fetch = vi.fn()
      .mockResolvedValueOnce(response())
      .mockResolvedValueOnce({ success: true, data: { id: notification.id, is_read: true } })
    const { root } = mount({
      session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['notification.read', 'notification.update'] }),
      fetch,
    })
    await flush()
    await clickText(root, 'Mark read')
    expect(fetch).toHaveBeenNthCalledWith(2, '/api/v1/notifications/' + notification.id, {
      method: 'PATCH',
      headers: { 'x-csrf-token': 'csrf-token' },
      body: { is_read: true },
      retry: 0,
    })
    expect(root.textContent).toContain('0 belum dibaca / unread')
    expect(root.textContent).toContain('Dibaca / Read')
  })

  it('marks all notifications read and synchronizes the shell event', async () => {
    const fetch = vi.fn()
      .mockResolvedValueOnce(response())
      .mockResolvedValueOnce(null)
    const dispatch = vi.spyOn(window, 'dispatchEvent')
    const { root } = mount({
      session: ref({ user: { role_name: 'PLATFORM_ADMIN' }, permissions: ['notification.read', 'notification.update'] }),
      fetch,
    })
    await flush()
    await clickText(root, 'Mark all read')
    expect(fetch).toHaveBeenNthCalledWith(2, '/api/v1/notifications/read-all', {
      method: 'POST',
      headers: { 'x-csrf-token': 'csrf-token' },
      retry: 0,
    })
    expect(root.textContent).toContain('0 belum dibaca / unread')
    expect(dispatch).toHaveBeenCalled()
  })

  it('does not request notifications without notification.read', async () => {
    const fetch = vi.fn()
    const { root } = mount({
      session: ref({ user: { role_name: 'FIELD_ENGINEER' }, permissions: [] }),
      fetch,
    })
    await flush()
    expect(fetch).not.toHaveBeenCalled()
    expect(root.textContent).toContain('tidak memiliki izin melihat notifikasi')
  })

  it('preserves last successful rows and identifies stale data after a refresh failure', async () => {
    const fetch = vi.fn().mockResolvedValueOnce(response()).mockRejectedValueOnce({ statusCode: 503 })
    const { root } = mount({
      session: ref({ user: { role_name: 'FACILITY_ADMIN' }, permissions: ['notification.read'] }),
      fetch,
    })
    await flush()
    await clickText(root, 'Refresh')
    expect(root.textContent).toContain('Tiket baru / New ticket')
    expect(root.textContent).toContain('Menampilkan data terakhir yang berhasil dimuat')
  })
})
