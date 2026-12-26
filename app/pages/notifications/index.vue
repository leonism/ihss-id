<script setup lang="ts">
type NotificationRow = {
  id: string
  type: string
  title: string
  body: string
  reference_id: string | null
  reference_type: string | null
  is_read: boolean
  created_at: string
}
type NotificationResponse = {
  data: NotificationRow[]
  meta: {
    pagination: { page: number; page_size: number; total: number; total_pages: number }
    unread_count: number
  }
}
const session = useAuthSession()
const csrf = useCookie('ihss_csrf')
const canRead = computed(() => session.value?.permissions?.includes('notification.read') === true)
const canUpdate = computed(() => session.value?.permissions?.includes('notification.update') === true)
const rows = ref<NotificationRow[]>([])
const pageNo = ref(1)
const totalPages = ref(0)
const total = ref(0)
const unreadCount = ref(0)
const readFilter = ref('')
const typeFilter = ref('')
const loading = ref(false)
const loaded = ref(false)
const refreshing = ref(false)
const stale = ref(false)
const busyId = ref('')
const busyAll = ref(false)
const error = ref('')
const success = ref('')

function referenceHref(row: NotificationRow): string | null {
  if (!row.reference_id || !row.reference_type) return null
  const routes: Record<string, string> = {
    TICKET: '/tickets/',
    PM: '/maintenance/',
    DISTRIBUTION: '/distributions/',
    HANDOVER: '/handovers/',
    TRAINING: '/trainings/',
    UJI_FUNGSI: '/functional-tests/',
  }
  const route = routes[row.reference_type]
  return route ? route + row.reference_id : null
}
function dateLabel(value: string) {
  const date = new Date(value)
  return Number.isFinite(date.getTime()) ? new Intl.DateTimeFormat('id-ID', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Jakarta' }).format(date) : value
}
async function load(force = false) {
  if (!canRead.value || (loaded.value && !force)) return
  loading.value = !loaded.value
  refreshing.value = loaded.value
  error.value = ''
  try {
    const response = await $fetch<NotificationResponse>('/api/v1/notifications', {
      query: {
        page: pageNo.value,
        page_size: 25,
        ...(readFilter.value ? { is_read: readFilter.value } : {}),
        ...(typeFilter.value ? { type: typeFilter.value } : {}),
      },
      retry: 0,
    })
    rows.value = response.data
    total.value = response.meta.pagination.total
    totalPages.value = response.meta.pagination.total_pages
    unreadCount.value = response.meta.unread_count
    loaded.value = true
    stale.value = false
  } catch {
    error.value = rows.value.length
      ? 'Pembaruan gagal. Data terakhir tetap ditampilkan dan mungkin sudah usang. / Refresh failed; the last successful data may be stale.'
      : 'Notifikasi tidak dapat dimuat. Periksa koneksi atau cakupan akses. / Notifications could not be loaded.'
    stale.value = rows.value.length > 0
  } finally {
    loading.value = false
    refreshing.value = false
  }
}
function applyFilters() {
  pageNo.value = 1
  loaded.value = false
  load(true)
}
function changePage(next: number) {
  if (next < 1 || next > totalPages.value) return
  pageNo.value = next
  load(true)
}
async function markRead(row: NotificationRow) {
  if (!canUpdate.value || row.is_read || busyId.value) return
  busyId.value = row.id
  error.value = ''
  success.value = ''
  try {
    await $fetch('/api/v1/notifications/' + row.id, {
      method: 'PATCH',
      headers: { 'x-csrf-token': csrf.value || '' },
      body: { is_read: true },
      retry: 0,
    })
    row.is_read = true
    unreadCount.value = Math.max(0, unreadCount.value - 1)
    if (readFilter.value === 'false') {
      rows.value = rows.value.filter(item => item.id !== row.id)
      total.value = Math.max(0, total.value - 1)
      totalPages.value = total.value ? Math.ceil(total.value / 25) : 0
      if (rows.value.length === 0 && pageNo.value > 1) {
        pageNo.value -= 1
        await load(true)
      }
    }
    window.dispatchEvent(new Event('ihss:notifications-updated'))
  } catch {
    error.value = 'Status notifikasi tidak dapat diperbarui. / Notification could not be marked read.'
  } finally {
    busyId.value = ''
  }
}
async function markAllRead() {
  if (!canUpdate.value || unreadCount.value === 0 || busyAll.value) return
  busyAll.value = true
  error.value = ''
  success.value = ''
  try {
    await $fetch('/api/v1/notifications/read-all', {
      method: 'POST',
      headers: { 'x-csrf-token': csrf.value || '' },
      retry: 0,
    })
    if (readFilter.value === 'false') {
      rows.value = []
      total.value = 0
      totalPages.value = 0
    } else {
      rows.value = rows.value.map(row => ({ ...row, is_read: true }))
    }
    unreadCount.value = 0
    window.dispatchEvent(new Event('ihss:notifications-updated'))
    success.value = 'Semua notifikasi ditandai telah dibaca. / All notifications marked as read.'
  } catch {
    error.value = 'Notifikasi belum dapat ditandai sebagai dibaca. / Notifications could not be marked read.'
  } finally {
    busyAll.value = false
  }
}
watch(canRead, (allowed) => { if (allowed && !loaded.value) load(true) }, { immediate: true })
</script>

<template>
<section class="space-y-6">
  <header class="flex flex-wrap items-start justify-between gap-3">
    <div>
      <h1 class="text-2xl font-semibold">Notifikasi / Notifications</h1>
      <p class="text-sm text-muted-foreground">Pembaruan operasional yang ditujukan kepada akun Anda. / Operational updates addressed to your account.</p>
      <p class="mt-1 text-sm" aria-live="polite">{{ unreadCount }} belum dibaca / unread</p>
    </div>
    <div class="flex flex-wrap gap-2">
      <button class="rounded-md border px-3 py-2 text-sm" :disabled="loading || refreshing" @click="load(true)">Muat ulang / Refresh</button>
      <button v-if="canUpdate" class="rounded-md border px-3 py-2 text-sm" :disabled="busyAll || unreadCount === 0" @click="markAllRead">Tandai semua dibaca / Mark all read</button>
    </div>
  </header>

  <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin melihat notifikasi. / You cannot view notifications.</p>
  <template v-else>
    <p v-if="error" role="alert" class="rounded-lg border border-destructive/40 p-3 text-sm">{{ error }}</p>
    <p v-if="success" role="status" class="rounded-lg border p-3 text-sm">{{ success }}</p>
    <p v-if="stale" role="status" class="rounded-lg border p-3 text-sm">Menampilkan data terakhir yang berhasil dimuat. / Showing the last successfully loaded data.</p>

    <section class="flex flex-wrap items-end gap-3 rounded-xl border bg-background p-4">
      <label class="grid gap-1 text-sm">Status baca / Read status
        <select v-model="readFilter" class="rounded-md border bg-background px-3 py-2">
          <option value="">Semua / All</option>
          <option value="false">Belum dibaca / Unread</option>
          <option value="true">Sudah dibaca / Read</option>
        </select>
      </label>
      <label class="grid gap-1 text-sm">Jenis / Type
        <select v-model="typeFilter" class="rounded-md border bg-background px-3 py-2">
          <option value="">Semua jenis / All types</option>
          <option value="TICKET_CREATED">Tiket dibuat / Ticket created</option>
          <option value="TICKET_RESPONDED">Tiket ditindaklanjuti / Ticket updated</option>
          <option value="TICKET_RESOLVED">Tiket selesai / Ticket resolved</option>
          <option value="DELIVERY_ARRIVED">Pengiriman diterima / Delivery received</option>
          <option value="HANDOVER_COMPLETE">Serah terima selesai / Handover completed</option>
          <option value="PM_DUE">Jadwal pemeliharaan / PM due</option>
          <option value="PM_COMPLETED">Pemeliharaan selesai / PM completed</option>
          <option value="SLA_BREACH">SLA terlewati / SLA breached</option>
        </select>
      </label>
      <button class="rounded-md border px-3 py-2 text-sm" :disabled="loading || refreshing" @click="applyFilters">Terapkan / Apply</button>
    </section>

    <p v-if="loading" role="status" class="rounded-lg border bg-background p-5">Memuat notifikasi... / Loading notifications...</p>
    <section v-else-if="rows.length === 0" class="rounded-xl border bg-background p-8 text-center">
      <h2 class="font-medium">Belum ada notifikasi / No notifications</h2>
      <p class="mt-1 text-sm text-muted-foreground">Notifikasi baru akan muncul di sini ketika ada pembaruan yang relevan. / Relevant updates will appear here.</p>
    </section>
    <section v-else class="space-y-3">
      <article v-for="row in rows" :key="row.id" class="rounded-xl border bg-background p-4" :class="row.is_read ? 'opacity-80' : 'border-primary/40'">
        <div class="flex flex-wrap items-start justify-between gap-2">
          <div class="min-w-0">
            <p class="font-medium">{{ row.title }}</p>
            <p class="mt-1 whitespace-pre-wrap text-sm text-muted-foreground">{{ row.body }}</p>
            <p class="mt-2 text-xs text-muted-foreground">{{ dateLabel(row.created_at) }}</p>
          </div>
          <span class="rounded-full border px-2 py-1 text-xs">{{ row.is_read ? 'Dibaca / Read' : 'Baru / Unread' }}</span>
        </div>
        <div class="mt-3 flex flex-wrap gap-3 text-sm">
          <NuxtLink v-if="referenceHref(row)" :to="referenceHref(row)!" class="underline">Buka detail / Open details</NuxtLink>
          <button v-if="canUpdate && !row.is_read" class="underline disabled:opacity-50" :disabled="busyId === row.id" @click="markRead(row)">Tandai dibaca / Mark read</button>
        </div>
      </article>
    </section>

    <footer v-if="totalPages > 1" class="flex items-center justify-between gap-3">
      <p class="text-sm text-muted-foreground">{{ total }} notifikasi / notifications</p>
      <div class="flex gap-2">
        <button class="rounded-md border px-3 py-2 text-sm" :disabled="pageNo <= 1 || loading || refreshing" @click="changePage(pageNo - 1)">Sebelumnya / Previous</button>
        <span class="self-center text-sm">{{ pageNo }} / {{ totalPages }}</span>
        <button class="rounded-md border px-3 py-2 text-sm" :disabled="pageNo >= totalPages || loading || refreshing" @click="changePage(pageNo + 1)">Berikutnya / Next</button>
      </div>
    </footer>
  </template>
</section>
</template>
