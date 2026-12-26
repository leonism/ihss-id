<script setup lang="ts">
type DashboardSections = {
  equipment?: { total: number; active: number; under_maintenance: number; downtime: number }
  maintenance?: { pending: number; overdue: number }
  tickets?: { open: number; sla_breached: number }
  distributions?: { on_delivery: number }
  facilities?: { active: number }
  notifications?: { unread: number }
}
type DashboardResponse = { data: { sections: DashboardSections } }

const session = useAuthSession()
const canRead = computed(() => session.value?.permissions?.includes('dashboard.read') === true)
const summary = ref<DashboardSections | null>(null)
const loading = ref(false)
const loaded = ref(false)
const stale = ref(false)
const error = ref('')

const cards = computed(() => {
  const value = summary.value
  if (!value) return []
  const result: Array<{ key: string; label: string; value: number; description: string }> = []
  if (value.equipment) result.push(
    { key: 'equipment-total', label: 'Total peralatan / Total equipment', value: value.equipment.total, description: 'Terlihat dalam cakupan akun / Visible in your account scope' },
    { key: 'equipment-active', label: 'Peralatan aktif / Active equipment', value: value.equipment.active, description: 'Status ACTIVE' },
    { key: 'equipment-maintenance', label: 'Dalam pemeliharaan / Under maintenance', value: value.equipment.under_maintenance, description: 'Status UNDER_MAINTENANCE' },
    { key: 'equipment-downtime', label: 'Downtime', value: value.equipment.downtime, description: 'Status DOWNTIME' },
  )
  if (value.maintenance) result.push(
    { key: 'pm-pending', label: 'PM belum selesai / Pending PM', value: value.maintenance.pending, description: 'Jadwal berstatus BELUM_SELESAI' },
    { key: 'pm-overdue', label: 'PM terlambat / Overdue PM', value: value.maintenance.overdue, description: 'Tanggal jatuh tempo sebelum hari ini (WIB)' },
  )
  if (value.tickets) result.push(
    { key: 'tickets-open', label: 'Tiket terbuka / Open tickets', value: value.tickets.open, description: 'PENDING atau ON_PROGRESS' },
    { key: 'tickets-sla', label: 'SLA terlewati / SLA breached', value: value.tickets.sla_breached, description: 'Tiket PENDING melewati sla_deadline' },
  )
  if (value.distributions) result.push({ key: 'distribution-transit', label: 'Dalam pengiriman / In delivery', value: value.distributions.on_delivery, description: 'Distribusi berstatus ON_DELIVERY' })
  if (value.facilities) result.push({ key: 'facilities-active', label: 'Fasilitas aktif / Active facilities', value: value.facilities.active, description: 'Fasilitas aktif dalam cakupan akun' })
  if (value.notifications) result.push({ key: 'notifications-unread', label: 'Notifikasi belum dibaca / Unread notifications', value: value.notifications.unread, description: 'Notifikasi milik akun ini' })
  return result
})

async function load() {
  if (!canRead.value) return
  loading.value = !loaded.value
  error.value = ''
  try {
    const response = await $fetch<DashboardResponse>('/api/v1/dashboard/summary', { retry: 0 })
    summary.value = response.data.sections
    loaded.value = true
    stale.value = false
  } catch {
    error.value = summary.value
      ? 'Pembaruan gagal. Data terakhir tetap ditampilkan. / Refresh failed. Showing the last successful data.'
      : 'Ringkasan dashboard tidak dapat dimuat. / Dashboard summary could not be loaded.'
    stale.value = summary.value !== null
  } finally {
    loading.value = false
  }
}

watch(canRead, (allowed) => { if (allowed && !loaded.value) load() }, { immediate: true })
</script>

<template>
  <section class="space-y-6">
    <header>
      <h1 class="text-2xl font-semibold">Dashboard</h1>
      <p class="text-sm text-muted-foreground">Ringkasan operasional sesuai cakupan akses Anda. / Operational summary within your access scope.</p>
    </header>

    <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin melihat dashboard. / You cannot view the dashboard.</p>
    <template v-else>
      <p v-if="error" role="alert" class="rounded-lg border border-destructive/40 p-3 text-sm">{{ error }}</p>
      <p v-if="stale" role="status" class="rounded-lg border p-3 text-sm">Menampilkan data terakhir yang berhasil dimuat. / Showing the last successfully loaded data.</p>
      <div class="flex justify-end">
        <button class="rounded-md border px-3 py-2 text-sm" :disabled="loading" @click="load">Muat ulang / Refresh</button>
      </div>
      <p v-if="loading" role="status" class="rounded-xl border bg-background p-6">Memuat ringkasan... / Loading summary...</p>
      <div v-else-if="cards.length" class="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
        <article v-for="card in cards" :key="card.key" class="rounded-xl border bg-background p-4">
          <p class="text-sm text-muted-foreground">{{ card.label }}</p>
          <p class="mt-2 text-3xl font-semibold tabular-nums">{{ card.value.toLocaleString('id-ID') }}</p>
          <p class="mt-1 text-xs text-muted-foreground">{{ card.description }}</p>
        </article>
      </div>
      <p v-else-if="loaded" class="rounded-xl border bg-background p-6 text-sm text-muted-foreground">Belum ada ringkasan yang tersedia untuk peran ini. / No summary is available for this role yet.</p>

      <section class="rounded-xl border border-dashed p-5">
        <h2 class="font-medium">Utilisasi layanan / Service utilization</h2>
        <p class="mt-1 text-sm text-muted-foreground">Belum tersedia. Sumber data, periode, pembilang, dan penyebut resmi harus disetujui sebelum KPI ini dihitung. / Not available. The official source, period, numerator, and denominator must be approved before this KPI is calculated.</p>
      </section>
    </template>
  </section>
</template>
