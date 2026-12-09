<script setup lang="ts">
type Pagination = { page: number; page_size: number; total: number; total_pages: number }
type Distribution = {
  id: string
  batch_code: string
  resi_number: string
  carrier: string | null
  dispatch_date: string
  estimated_delivery_date: string | null
  actual_delivery_date: string | null
  status: 'ON_DELIVERY' | 'SELESAI'
  facility: { name: string; facility_code: string } | null
}
type Response = { data: Distribution[]; meta: { pagination: Pagination } }

const session = useAuthSession()
const canRead = computed(() => session.value?.permissions?.includes('distribution.read') === true)
const canCreate = computed(() => session.value?.permissions?.includes('distribution.create') === true)
const rows = ref<Distribution[]>([])
const page = ref(1)
const pagination = ref<Pagination>({ page: 1, page_size: 25, total: 0, total_pages: 0 })
const search = ref('')
const status = ref('')
const loading = ref(false)
const loaded = ref(false)
const refreshing = ref(false)
const stale = ref(false)
const errorState = ref<'FORBIDDEN' | 'OFFLINE' | 'ERROR' | null>(null)
const requestId = ref<string | null>(null)
let sequence = 0

function parseError(cause: unknown) {
  const value = (cause || {}) as { statusCode?: number; status?: number; data?: { meta?: { request_id?: string } } }
  const code = value.statusCode ?? value.status ?? null
  return {
    kind: code === 403 ? 'FORBIDDEN' as const : code === null ? 'OFFLINE' as const : 'ERROR' as const,
    requestId: value.data?.meta?.request_id || null,
  }
}

async function load(force = false) {
  if (!canRead.value || (loaded.value && !force)) return
  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    errorState.value = 'OFFLINE'
    stale.value = rows.value.length > 0
    return
  }
  const current = ++sequence
  errorState.value = null
  requestId.value = null
  if (loaded.value) refreshing.value = true
  else loading.value = true
  try {
    const response = await $fetch<Response>('/api/v1/distributions', {
      query: {
        page: page.value,
        page_size: 25,
        sort: '-dispatch_date',
        ...(search.value.trim() ? { q: search.value.trim() } : {}),
        ...(status.value ? { status: status.value } : {}),
      },
      retry: 0,
    })
    if (current !== sequence) return
    rows.value = response.data
    pagination.value = response.meta.pagination
    loaded.value = true
    stale.value = false
  } catch (cause) {
    if (current !== sequence) return
    const parsed = parseError(cause)
    errorState.value = parsed.kind
    requestId.value = parsed.requestId
    stale.value = rows.value.length > 0
    if (parsed.kind === 'FORBIDDEN') {
      rows.value = []
      loaded.value = false
      stale.value = false
    }
  } finally {
    if (current === sequence) {
      loading.value = false
      refreshing.value = false
    }
  }
}

function searchRecords() {
  page.value = 1
  loaded.value = false
  load(true)
}
function changePage(next: number) {
  if (next < 1 || next > pagination.value.total_pages) return
  page.value = next
  load(true)
}
function dateLabel(value: string | null) {
  if (!value) return 'Belum tersedia / Not available'
  return new Date(value + 'T00:00:00').toLocaleDateString('id-ID', { dateStyle: 'medium' })
}

onMounted(() => load())
</script>

<template>
  <section class="space-y-6">
    <header class="flex flex-wrap items-start justify-between gap-3">
      <div class="space-y-2">
        <h1 class="text-2xl font-semibold tracking-tight">Distribusi & Pengiriman / <span lang="en">Distribution & Delivery</span></h1>
        <p class="text-sm text-muted-foreground">Pantau batch pengiriman dan konfirmasi penerimaan peralatan. / <span lang="en">Track shipment batches and equipment receipt confirmation.</span></p>
      </div>
      <NuxtLink v-if="canCreate" to="/distributions/new" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground">
        Buat distribusi / <span lang="en">Create distribution</span>
      </NuxtLink>
    </header>

    <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">
      Anda tidak memiliki izin untuk melihat distribusi. / <span lang="en">You do not have permission to view distributions.</span>
    </p>

    <template v-else>
      <form class="grid gap-3 sm:grid-cols-[1fr_220px_auto_auto]" @submit.prevent="searchRecords">
        <div class="space-y-1">
          <label for="distribution-search" class="text-sm font-medium">Cari batch atau nomor resi / <span lang="en">Search batch or tracking number</span></label>
          <input id="distribution-search" v-model="search" type="search" maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm" placeholder="Kode batch / nomor resi">
        </div>
        <div class="space-y-1">
          <label for="distribution-status" class="text-sm font-medium">Status / <span lang="en">Status</span></label>
          <select id="distribution-status" v-model="status" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
            <option value="">Semua status / All statuses</option>
            <option value="ON_DELIVERY">Dalam pengiriman / On delivery</option>
            <option value="SELESAI">Selesai / Completed</option>
          </select>
        </div>
        <button type="submit" class="self-end rounded-md border px-4 py-2 text-sm font-medium" :disabled="loading || refreshing">Cari / <span lang="en">Search</span></button>
        <button type="button" class="self-end rounded-md border px-4 py-2 text-sm" :disabled="loading || refreshing" @click="load(true)">Muat ulang / <span lang="en">Refresh</span></button>
      </form>

      <p v-if="refreshing" role="status" aria-live="polite" class="text-sm text-muted-foreground">Memperbarui daftar… / <span lang="en">Refreshing the list…</span></p>
      <p v-if="stale" role="status" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        Data ditampilkan dari pemuatan terakhir dan mungkin sudah usang. / <span lang="en">The displayed data may be stale.</span>
      </p>
      <div v-if="loading && !loaded" role="status" aria-busy="true" class="rounded-xl border bg-background p-6">
        Memuat distribusi… / <span lang="en">Loading distributions…</span>
      </div>
      <div v-else-if="errorState && rows.length === 0" class="space-y-3 rounded-xl border bg-background p-6">
        <p v-if="errorState === 'FORBIDDEN'" role="alert">Anda tidak memiliki akses ke distribusi. / <span lang="en">You do not have access to distributions.</span></p>
        <p v-else-if="errorState === 'OFFLINE'" role="alert">Anda sedang offline. Periksa koneksi lalu coba lagi. / <span lang="en">You are offline. Check your connection and retry.</span></p>
        <p v-else role="alert">Daftar distribusi tidak dapat dimuat. / <span lang="en">The distribution list could not be loaded.</span></p>
        <p v-if="requestId" class="text-xs text-muted-foreground">ID permintaan / <span lang="en">Request ID</span>: {{ requestId }}</p>
        <button type="button" class="rounded-md border px-3 py-2 text-sm" @click="load(true)">Coba lagi / <span lang="en">Retry</span></button>
      </div>
      <div v-else-if="loaded && rows.length === 0" class="rounded-xl border bg-background p-6">
        <p class="font-medium">{{ search || status ? 'Tidak ada distribusi yang cocok. / No distributions match the filters.' : 'Belum ada batch distribusi. / No distribution batches yet.' }}</p>
        <p class="mt-1 text-sm text-muted-foreground">Periksa kembali setelah batch dibuat. / <span lang="en">Check again after a batch is created.</span></p>
      </div>
      <div v-else-if="rows.length" class="overflow-hidden rounded-xl border bg-background">
        <div class="overflow-x-auto">
          <table class="w-full min-w-[780px] text-left text-sm">
            <caption class="sr-only">Daftar distribusi / Distribution list</caption>
            <thead class="border-b bg-muted/40 text-muted-foreground">
              <tr>
                <th scope="col" class="px-4 py-3 font-medium">Batch / Shipment</th>
                <th scope="col" class="px-4 py-3 font-medium">Fasilitas / Facility</th>
                <th scope="col" class="px-4 py-3 font-medium">Nomor resi / Tracking</th>
                <th scope="col" class="px-4 py-3 font-medium">Tanggal kirim / Dispatch</th>
                <th scope="col" class="px-4 py-3 font-medium">Estimasi / ETA</th>
                <th scope="col" class="px-4 py-3 font-medium">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y">
              <tr v-for="item in rows" :key="item.id" class="hover:bg-muted/20">
                <td class="px-4 py-3">
                  <NuxtLink :to="'/distributions/' + item.id" class="font-medium underline-offset-4 hover:underline">{{ item.batch_code }}</NuxtLink>
                  <p class="text-xs text-muted-foreground">{{ item.carrier || 'Kurir belum dicatat / Carrier not recorded' }}</p>
                </td>
                <td class="px-4 py-3">{{ item.facility?.name || '—' }}<p class="text-xs text-muted-foreground">{{ item.facility?.facility_code }}</p></td>
                <td class="px-4 py-3 font-mono text-xs">{{ item.resi_number }}</td>
                <td class="px-4 py-3">{{ dateLabel(item.dispatch_date) }}</td>
                <td class="px-4 py-3">{{ dateLabel(item.estimated_delivery_date) }}</td>
                <td class="px-4 py-3">
                  <span class="rounded-full border px-2 py-1 text-xs">{{ item.status === 'SELESAI' ? 'Selesai / Completed' : 'Dalam pengiriman / On delivery' }}</span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
        <footer class="flex flex-wrap items-center justify-between gap-3 border-t p-3 text-sm">
          <p class="text-muted-foreground">{{ pagination.total }} batch</p>
          <div class="flex items-center gap-2">
            <button type="button" class="rounded-md border px-3 py-1.5" :disabled="page <= 1 || loading" @click="changePage(page - 1)">Sebelumnya / <span lang="en">Previous</span></button>
            <span aria-live="polite" class="text-muted-foreground">Halaman / <span lang="en">Page</span> {{ page }} / {{ pagination.total_pages }}</span>
            <button type="button" class="rounded-md border px-3 py-1.5" :disabled="page >= pagination.total_pages || loading" @click="changePage(page + 1)">Berikutnya / <span lang="en">Next</span></button>
          </div>
        </footer>
      </div>
    </template>
  </section>
</template>
