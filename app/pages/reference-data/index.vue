<script setup lang="ts">
type Tab = 'regions' | 'facilities' | 'categories'
type Pagination = { page: number; page_size: number; total: number; total_pages: number }
type Region = {
  id: string
  province_name: string
  province_code: string
  city_name: string
  city_code: string | null
  district_name: string | null
  district_code: string | null
}
type Facility = {
  id: string
  facility_code: string
  name: string
  facility_type: string
  region_id: string
  is_active: boolean
  region: Pick<Region, 'province_name' | 'city_name'> | null
}
type Category = {
  id: string
  category_name: string
  description: string | null
  maintenance_interval_days: number
  default_maintenance_type: string
}
type ListResponse<T> = { data: T[]; meta: { pagination: Pagination } }
type ErrorState = { kind: 'FORBIDDEN' | 'OFFLINE' | 'ERROR'; requestId: string | null }

const session = useAuthSession()
const allowed = computed(() => session.value?.permissions?.includes('reference.read') === true)
const activeTab = ref<Tab>('regions')
const search = ref('')
const pages = reactive<Record<Tab, number>>({ regions: 1, facilities: 1, categories: 1 })
const rows = reactive<{ regions: Region[]; facilities: Facility[]; categories: Category[] }>({
  regions: [],
  facilities: [],
  categories: [],
})
const pagination = reactive<Record<Tab, Pagination>>({
  regions: { page: 1, page_size: 25, total: 0, total_pages: 0 },
  facilities: { page: 1, page_size: 25, total: 0, total_pages: 0 },
  categories: { page: 1, page_size: 25, total: 0, total_pages: 0 },
})
const loaded = reactive<Record<Tab, boolean>>({ regions: false, facilities: false, categories: false })
const loading = ref(false)
const refreshing = ref(false)
const errorState = ref<ErrorState | null>(null)
const stale = ref(false)
const lastLoadedAt = ref<number | null>(null)
let requestSequence = 0

const currentRows = computed(() => rows[activeTab.value])
const currentPagination = computed(() => pagination[activeTab.value])
const currentLoaded = computed(() => loaded[activeTab.value])
const hasSearch = computed(() => Boolean(search.value.trim()))
const lastLoadedLabel = computed(() => lastLoadedAt.value
  ? new Date(lastLoadedAt.value).toLocaleString('id-ID', { dateStyle: 'medium', timeStyle: 'short' })
  : '')

function errorDetails(cause: unknown): ErrorState {
  const value = (cause || {}) as {
    statusCode?: number
    status?: number
    data?: { meta?: { request_id?: string } }
  }
  const status = value.statusCode ?? value.status ?? null
  return {
    kind: status === 403 ? 'FORBIDDEN' : status === null ? 'OFFLINE' : 'ERROR',
    requestId: value.data?.meta?.request_id || null,
  }
}

function endpointFor(tab: Tab): string {
  if (tab === 'regions') return '/api/v1/regions'
  if (tab === 'facilities') return '/api/v1/facilities'
  return '/api/v1/equipment-categories'
}

async function loadActive(force = false) {
  if (!allowed.value) return
  const tab = activeTab.value
  if (!force && loaded[tab]) return

  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    errorState.value = { kind: 'OFFLINE', requestId: null }
    stale.value = rows[tab].length > 0
    return
  }

  const sequence = ++requestSequence
  errorState.value = null
  stale.value = false
  if (loaded[tab]) refreshing.value = true
  else loading.value = true

  try {
    const response = await $fetch<ListResponse<Region | Facility | Category>>(endpointFor(tab), {
      query: { page: pages[tab], page_size: 25, ...(search.value.trim() ? { q: search.value.trim() } : {}) },
      retry: 0,
    })

    if (sequence !== requestSequence || tab !== activeTab.value) return
    if (tab === 'regions') rows.regions = response.data as Region[]
    else if (tab === 'facilities') rows.facilities = response.data as Facility[]
    else rows.categories = response.data as Category[]
    pagination[tab] = response.meta.pagination
    loaded[tab] = true
    lastLoadedAt.value = Date.now()
    stale.value = false
  } catch (cause) {
    if (sequence !== requestSequence || tab !== activeTab.value) return
    errorState.value = errorDetails(cause)
    stale.value = rows[tab].length > 0
    if (errorState.value.kind === 'FORBIDDEN') {
      rows[tab] = []
      loaded[tab] = false
      stale.value = false
    }
  } finally {
    if (sequence === requestSequence) {
      loading.value = false
      refreshing.value = false
    }
  }
}

function selectTab(tab: Tab) {
  if (tab === activeTab.value) return
  activeTab.value = tab
  search.value = ''
  pages[tab] = 1
  errorState.value = null
  stale.value = false
  loadActive()
}

function applySearch() {
  pages[activeTab.value] = 1
  loaded[activeTab.value] = false
  loadActive(true)
}

function changePage(nextPage: number) {
  if (nextPage < 1 || nextPage > currentPagination.value.total_pages) return
  pages[activeTab.value] = nextPage
  loadActive(true)
}

onMounted(() => {
  loadActive()
})
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-2">
      <div>
        <h1 class="text-2xl font-semibold tracking-tight">Data Referensi / <span lang="en">Reference Data</span></h1>
        <p class="text-sm text-muted-foreground">Wilayah, fasilitas, dan kategori peralatan yang tersedia dalam cakupan akses Anda. / <span lang="en">Regions, facilities, and equipment categories available within your access scope.</span></p>
      </div>
      <p class="rounded-lg border bg-background p-3 text-sm text-muted-foreground">
        Data wilayah mengikuti snapshot yang tersedia. Dataset nasional BPS belum disetujui untuk impor; daftar ini bukan pernyataan kelengkapan nasional. / <span lang="en">Regions reflect the available snapshot. The national BPS dataset has not been approved for import; this list does not claim national completeness.</span>
      </p>
    </header>

    <p v-if="!allowed" role="alert" class="rounded-xl border bg-background p-6">
      Anda tidak memiliki izin untuk melihat data referensi. / <span lang="en">You do not have permission to view reference data.</span>
    </p>

    <template v-else>
      <div role="tablist" aria-label="Jenis data referensi / Reference data type" class="flex flex-wrap gap-2">
        <button type="button" role="tab" :aria-selected="activeTab === 'regions'" class="rounded-md border px-3 py-2 text-sm" :class="activeTab === 'regions' ? 'bg-muted font-semibold' : 'bg-background'" @click="selectTab('regions')">
          Wilayah / <span lang="en">Regions</span>
        </button>
        <button type="button" role="tab" :aria-selected="activeTab === 'facilities'" class="rounded-md border px-3 py-2 text-sm" :class="activeTab === 'facilities' ? 'bg-muted font-semibold' : 'bg-background'" @click="selectTab('facilities')">
          Fasilitas / <span lang="en">Facilities</span>
        </button>
        <button type="button" role="tab" :aria-selected="activeTab === 'categories'" class="rounded-md border px-3 py-2 text-sm" :class="activeTab === 'categories' ? 'bg-muted font-semibold' : 'bg-background'" @click="selectTab('categories')">
          Kategori Peralatan / <span lang="en">Equipment Categories</span>
        </button>
      </div>

      <form class="flex flex-col gap-3 sm:flex-row" @submit.prevent="applySearch">
        <div class="min-w-0 flex-1 space-y-1">
          <label for="reference-search" class="text-sm font-medium">Cari data / <span lang="en">Search records</span></label>
          <input id="reference-search" v-model="search" maxlength="100" type="search" class="w-full rounded-md border bg-background px-3 py-2 text-sm" :placeholder="activeTab === 'regions' ? 'Nama provinsi atau kota / Province or city' : activeTab === 'facilities' ? 'Nama atau kode fasilitas / Facility name or code' : 'Nama atau deskripsi kategori / Category name or description'">
        </div>
        <div class="flex items-end gap-2">
          <button type="submit" class="rounded-md border bg-background px-4 py-2 text-sm font-medium" :disabled="loading || refreshing">
            Cari / <span lang="en">Search</span>
          </button>
          <button type="button" class="rounded-md border px-4 py-2 text-sm" :disabled="loading || refreshing" @click="loadActive(true)">
            Muat ulang / <span lang="en">Refresh</span>
          </button>
        </div>
      </form>

      <p v-if="errorState?.kind === 'OFFLINE'" role="status" aria-live="polite" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        Anda sedang offline. Periksa koneksi lalu coba lagi. / <span lang="en">You are offline. Check your connection and retry.</span>
      </p>
      <p v-if="refreshing" role="status" aria-live="polite" class="text-sm text-muted-foreground">
        Menyegarkan data… / <span lang="en">Refreshing data…</span>
      </p>
      <p v-if="stale" role="status" aria-live="polite" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        Data yang ditampilkan berasal dari pemuatan terakhir dan mungkin sudah usang. / <span lang="en">The displayed data is from the last successful load and may be stale.</span>
      </p>
      <p v-if="lastLoadedLabel" class="text-xs text-muted-foreground">
        Terakhir berhasil dimuat / <span lang="en">Last successful refresh</span>: {{ lastLoadedLabel }}
      </p>

      <div v-if="loading && !currentLoaded" role="status" aria-busy="true" aria-live="polite" class="rounded-xl border bg-background p-6">
        <p>Memuat data referensi… / <span lang="en">Loading reference data…</span></p>
        <div class="mt-3 space-y-2">
          <div v-for="item in 3" :key="item" class="h-8 animate-pulse rounded bg-muted" />
        </div>
      </div>

      <div v-if="errorState?.kind === 'FORBIDDEN'" role="alert" class="rounded-xl border bg-background p-6">
        Anda tidak memiliki akses ke data ini. / <span lang="en">You do not have access to this data.</span>
      </div>
      <div v-else-if="errorState?.kind === 'ERROR'" class="space-y-3 rounded-xl border bg-background p-6">
        <p role="alert" class="text-sm text-red-600">
          Data referensi tidak dapat dimuat. / <span lang="en">Reference data could not be loaded.</span>
        </p>
        <p v-if="errorState.requestId" class="text-xs text-muted-foreground">
          ID permintaan / <span lang="en">Request ID</span>: {{ errorState.requestId }}
        </p>
        <button type="button" class="rounded-md border px-3 py-2 text-sm" :disabled="loading || refreshing" @click="loadActive(true)">
          Coba lagi / <span lang="en">Retry</span>
        </button>
      </div>

      <p v-if="currentLoaded && !loading && !refreshing && !currentRows.length && !errorState" role="status" class="rounded-xl border bg-background p-6">
        <template v-if="hasSearch">Tidak ada hasil yang cocok dengan pencarian. / <span lang="en">No records match this search.</span></template>
        <template v-else>Tidak ada data dalam cakupan yang tersedia. / <span lang="en">No records are available in this scope.</span></template>
      </p>

      <template v-if="currentRows.length">
        <div class="flex items-center justify-between gap-3 text-sm text-muted-foreground">
          <p>{{ currentPagination.total }} data / <span lang="en">records</span></p>
        </div>

        <div v-if="activeTab === 'regions'" class="max-w-full overflow-auto rounded-xl border bg-background">
          <table class="w-full min-w-[720px] text-left text-sm">
            <caption class="sr-only">Daftar wilayah / Region directory</caption>
            <thead class="border-b bg-muted">
              <tr>
                <th scope="col" class="p-3">Provinsi / <span lang="en">Province</span></th>
                <th scope="col" class="p-3">Kode provinsi / <span lang="en">Province code</span></th>
                <th scope="col" class="p-3">Kabupaten/kota / <span lang="en">City/regency</span></th>
                <th scope="col" class="p-3">Kode wilayah / <span lang="en">Area code</span></th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in rows.regions" :key="row.id" class="border-b last:border-0">
                <td class="p-3 font-medium">{{ row.province_name }}</td>
                <td class="p-3">{{ row.province_code }}</td>
                <td class="p-3">{{ row.city_name }}</td>
                <td class="p-3">{{ row.city_code || '—' }}</td>
              </tr>
            </tbody>
          </table>
        </div>

        <div v-else-if="activeTab === 'facilities'" class="max-w-full overflow-auto rounded-xl border bg-background">
          <table class="w-full min-w-[760px] text-left text-sm">
            <caption class="sr-only">Daftar fasilitas / Facility directory</caption>
            <thead class="border-b bg-muted">
              <tr>
                <th scope="col" class="p-3">Fasilitas / <span lang="en">Facility</span></th>
                <th scope="col" class="p-3">Kode / <span lang="en">Code</span></th>
                <th scope="col" class="p-3">Jenis / <span lang="en">Type</span></th>
                <th scope="col" class="p-3">Wilayah / <span lang="en">Region</span></th>
                <th scope="col" class="p-3">Status</th>
                <th scope="col" class="p-3">Detail</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in rows.facilities" :key="row.id" class="border-b last:border-0">
                <th scope="row" class="p-3 font-medium">{{ row.name }}</th>
                <td class="p-3">{{ row.facility_code }}</td>
                <td class="p-3">{{ row.facility_type }}</td>
                <td class="p-3">{{ row.region ? [row.region.city_name, row.region.province_name].filter(Boolean).join(', ') : '—' }}</td>
                <td class="p-3">{{ row.is_active ? 'Aktif / Active' : 'Nonaktif / Inactive' }}</td>
                <td class="p-3"><NuxtLink :to="'/reference-data/facilities/' + row.id" class="underline">Lihat / <span lang="en">View</span></NuxtLink></td>
              </tr>
            </tbody>
          </table>
        </div>

        <div v-else class="max-w-full overflow-auto rounded-xl border bg-background">
          <table class="w-full min-w-[680px] text-left text-sm">
            <caption class="sr-only">Kategori peralatan / Equipment categories</caption>
            <thead class="border-b bg-muted">
              <tr>
                <th scope="col" class="p-3">Kategori / <span lang="en">Category</span></th>
                <th scope="col" class="p-3">Deskripsi / <span lang="en">Description</span></th>
                <th scope="col" class="p-3">Interval pemeliharaan / <span lang="en">Maintenance interval</span></th>
                <th scope="col" class="p-3">Jenis default / <span lang="en">Default type</span></th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in rows.categories" :key="row.id" class="border-b last:border-0">
                <th scope="row" class="p-3 font-medium">{{ row.category_name }}</th>
                <td class="p-3">{{ row.description || '—' }}</td>
                <td class="p-3">{{ row.maintenance_interval_days }} hari / <span lang="en">days</span></td>
                <td class="p-3">{{ row.default_maintenance_type }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </template>

      <div v-if="currentLoaded && currentPagination.total_pages > 1" class="flex flex-wrap items-center justify-between gap-3">
        <p class="text-sm text-muted-foreground">Halaman {{ currentPagination.page }} dari {{ currentPagination.total_pages }} / <span lang="en">Page {{ currentPagination.page }} of {{ currentPagination.total_pages }}</span></p>
        <div class="flex gap-2">
          <button id="reference-previous-page" type="button" class="rounded-md border px-3 py-2 text-sm disabled:opacity-50" :disabled="loading || refreshing || currentPagination.page <= 1" @click="changePage(currentPagination.page - 1)">
            Sebelumnya / <span lang="en">Previous</span>
          </button>
          <button id="reference-next-page" type="button" class="rounded-md border px-3 py-2 text-sm disabled:opacity-50" :disabled="loading || refreshing || currentPagination.page >= currentPagination.total_pages" @click="changePage(currentPagination.page + 1)">
            Berikutnya / <span lang="en">Next</span>
          </button>
        </div>
      </div>
    </template>
  </section>
</template>
