<script setup lang="ts">
type Pagination = { page: number; page_size: number; total: number; total_pages: number }
type Equipment = {
  id: string
  product_code: string
  serial_number: string
  product_name: string
  category_id: string
  facility_id: string | null
  status: string
  manufacturer: string | null
  last_maintenance_at: string | null
  created_at: string
  category: { category_name: string } | null
  facility: { name: string; facility_code: string } | null
}
type EquipmentResponse = { data: Equipment[]; meta: { pagination: Pagination } }

const session = useAuthSession()
const canRead = computed(() => session.value?.permissions?.includes('equipment.read') === true)
const canCreate = computed(() => session.value?.permissions?.includes('equipment.create') === true)
const rows = ref<Equipment[]>([])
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

const statuses = [
  'PENDING_DELIVERY', 'ON_DELIVERY', 'DELIVERED', 'INSTALLATION', 'FUNCTIONAL_TEST',
  'TRAINING', 'HANDOVER', 'ACTIVE', 'UNDER_MAINTENANCE', 'DOWNTIME', 'DECOMMISSIONED',
]

function errorInfo(cause: unknown) {
  const item = (cause || {}) as { statusCode?: number; status?: number; data?: { meta?: { request_id?: string } } }
  const code = item.statusCode ?? item.status ?? null
  return {
    kind: code === 403 ? 'FORBIDDEN' as const : code === null ? 'OFFLINE' as const : 'ERROR' as const,
    requestId: item.data?.meta?.request_id || null,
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
    const response = await $fetch<EquipmentResponse>('/api/v1/equipment', {
      query: {
        page: page.value,
        page_size: 25,
        ...(search.value.trim() ? { q: search.value.trim() } : {}),
        ...(status.value ? { status: status.value } : {}),
        sort: '-created_at',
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
    const parsed = errorInfo(cause)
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

onMounted(() => load())
</script>

<template>
  <section class="space-y-6">
    <header class="flex flex-wrap items-start justify-between gap-3">
      <div class="space-y-2">
        <h1 class="text-2xl font-semibold tracking-tight">Registri Peralatan / <span lang="en">Equipment Registry</span></h1>
        <p class="text-sm text-muted-foreground">Daftar aset peralatan dalam cakupan akses Anda. / <span lang="en">Equipment assets available within your access scope.</span></p>
      </div>
      <NuxtLink v-if="canCreate" to="/equipment/new" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground">
        Tambah peralatan / <span lang="en">Add equipment</span>
      </NuxtLink>
    </header>

    <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">
      Anda tidak memiliki izin untuk melihat registri peralatan. / <span lang="en">You do not have permission to view the equipment registry.</span>
    </p>

    <template v-else>
      <form class="grid gap-3 sm:grid-cols-[1fr_220px_auto_auto]" @submit.prevent="searchRecords">
        <div class="space-y-1">
          <label for="equipment-search" class="text-sm font-medium">Cari nomor seri, kode atau nama / <span lang="en">Search serial, code or name</span></label>
          <input id="equipment-search" v-model="search" type="search" maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm" placeholder="Serial number / product code">
        </div>
        <div class="space-y-1">
          <label for="equipment-status" class="text-sm font-medium">Status</label>
          <select id="equipment-status" v-model="status" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
            <option value="">Semua status / All statuses</option>
            <option v-for="item in statuses" :key="item" :value="item">{{ item }}</option>
          </select>
        </div>
        <button type="submit" class="self-end rounded-md border px-4 py-2 text-sm font-medium" :disabled="loading || refreshing">Cari / <span lang="en">Search</span></button>
        <button type="button" class="self-end rounded-md border px-4 py-2 text-sm" :disabled="loading || refreshing" @click="load(true)">Muat ulang / <span lang="en">Refresh</span></button>
      </form>

      <p v-if="refreshing" role="status" aria-live="polite" class="text-sm text-muted-foreground">Memperbarui registri… / <span lang="en">Refreshing registry…</span></p>
      <p v-if="stale" role="status" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        Data ditampilkan dari pemuatan terakhir dan mungkin sudah usang. / <span lang="en">The displayed data is from the last successful load and may be stale.</span>
      </p>
      <div v-if="loading && !loaded" role="status" aria-busy="true" class="rounded-xl border bg-background p-6">
        Memuat registri peralatan… / <span lang="en">Loading equipment registry…</span>
      </div>
      <div v-else-if="errorState && rows.length === 0" class="space-y-3 rounded-xl border bg-background p-6">
        <p v-if="errorState === 'FORBIDDEN'" role="alert">Anda tidak memiliki akses ke registri ini. / <span lang="en">You do not have access to this registry.</span></p>
        <p v-else-if="errorState === 'OFFLINE'" role="alert">Anda sedang offline. Periksa koneksi lalu coba lagi. / <span lang="en">You are offline. Check your connection and retry.</span></p>
        <p v-else role="alert">Registri peralatan tidak dapat dimuat. / <span lang="en">The equipment registry could not be loaded.</span></p>
        <p v-if="requestId" class="text-xs text-muted-foreground">ID permintaan / <span lang="en">Request ID</span>: {{ requestId }}</p>
        <button type="button" class="rounded-md border px-3 py-2 text-sm" @click="load(true)">Coba lagi / <span lang="en">Retry</span></button>
      </div>
      <div v-else-if="loaded && rows.length === 0" class="rounded-xl border bg-background p-6">
        <p class="font-medium">{{ search || status ? 'Tidak ada peralatan yang cocok dengan filter. / No equipment matches these filters.' : 'Belum ada data peralatan. / No equipment records yet.' }}</p>
        <p class="mt-1 text-sm text-muted-foreground">Ubah filter atau periksa kembali setelah data tersedia. / <span lang="en">Change the filters or check again when records are available.</span></p>
      </div>
      <div v-else-if="rows.length" class="overflow-hidden rounded-xl border bg-background">
        <div class="overflow-x-auto">
          <table class="w-full min-w-[760px] text-left text-sm">
            <caption class="sr-only">Daftar registri peralatan / Equipment registry list</caption>
            <thead class="border-b bg-muted/40 text-muted-foreground">
              <tr>
                <th scope="col" class="px-4 py-3 font-medium">Peralatan / Equipment</th>
                <th scope="col" class="px-4 py-3 font-medium">Nomor seri / Serial</th>
                <th scope="col" class="px-4 py-3 font-medium">Fasilitas / Facility</th>
                <th scope="col" class="px-4 py-3 font-medium">Status</th>
                <th scope="col" class="px-4 py-3 font-medium">Kategori / Category</th>
              </tr>
            </thead>
            <tbody class="divide-y">
              <tr v-for="item in rows" :key="item.id" class="hover:bg-muted/20">
                <td class="px-4 py-3">
                  <NuxtLink :to="'/equipment/' + item.id" class="font-medium underline-offset-4 hover:underline">{{ item.product_name }}</NuxtLink>
                  <p class="text-xs text-muted-foreground">{{ item.product_code }}</p>
                </td>
                <td class="px-4 py-3 font-mono text-xs">{{ item.serial_number }}</td>
                <td class="px-4 py-3">{{ item.facility?.name || 'Belum ditetapkan / Unassigned' }}</td>
                <td class="px-4 py-3"><span class="rounded-full border px-2 py-1 text-xs">{{ item.status }}</span></td>
                <td class="px-4 py-3">{{ item.category?.category_name || '—' }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <footer class="flex flex-wrap items-center justify-between gap-3 border-t p-3 text-sm">
          <p class="text-muted-foreground">{{ pagination.total }} peralatan / <span lang="en">equipment</span></p>
          <div class="flex items-center gap-2">
            <button id="equipment-previous-page" type="button" class="rounded-md border px-3 py-1.5" :disabled="page <= 1 || loading" @click="changePage(page - 1)">Sebelumnya / <span lang="en">Previous</span></button>
            <span aria-live="polite" class="text-muted-foreground">Halaman / <span lang="en">Page</span> {{ page }} / {{ pagination.total_pages }}</span>
            <button id="equipment-next-page" type="button" class="rounded-md border px-3 py-1.5" :disabled="page >= pagination.total_pages || loading" @click="changePage(page + 1)">Berikutnya / <span lang="en">Next</span></button>
          </div>
        </footer>
      </div>
    </template>
  </section>
</template>
