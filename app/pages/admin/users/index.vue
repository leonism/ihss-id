<script setup lang="ts">
import {
  ADMIN_STATE_MESSAGES,
  buildUserListQuery,
  directoryEmptyState,
  formatDateTime,
  hasActiveDirectoryFilters,
  mapAdminError,
  ROLE_OPTIONS,
  USER_PAGE_SIZES,
  USER_SORT_OPTIONS,
} from '../../../utils/admin-users'

type DirectoryUser = {
  id: string
  username: string
  full_name: string
  email: string
  phone: string | null
  role: { id: string; name: string; display_name: string }
  facility: { id: string; name: string; facility_code: string } | null
  region: { id: string; province_name: string; city_name: string | null } | null
  jurisdictions: { level: 'PROVINCE' | 'CITY'; province_code: string; region_id: string | null }[]
  facility_id: string | null
  region_id: string | null
  is_active: boolean
  created_at: string
  updated_at: string
  last_login_at: string | null
}
type FacilityOption = { id: string; name: string; facility_code: string }
type RegionOption = { id: string; province_code: string; province_name: string; city_name: string | null }
type Paginated<T> = { data: T[]; meta: { pagination: { page: number; page_size: number; total: number; total_pages: number } } }

const session = useAuthSession()
const canRead = computed(() => session.value?.permissions?.includes('user.read') === true)
const canCreate = computed(() => session.value?.permissions?.includes('user.create') === true)

const filters = reactive({
  q: '',
  role: '',
  facilityId: '',
  regionId: '',
  isActive: '' as '' | 'true' | 'false',
  sort: '-created_at',
})
const page = ref(1)
const pageSize = ref(25)

const users = ref<DirectoryUser[]>([])
const pagination = ref({ page: 1, page_size: 25, total: 0, total_pages: 0 })
const loaded = ref(false)
const loading = ref(false)
const refreshing = ref(false)
const errorState = ref<ReturnType<typeof mapAdminError> | null>(null)
const lastLoadFailed = ref(false)
const lastLoadedAt = ref<number | null>(null)
const offline = ref(false)

const facilities = ref<FacilityOption[]>([])
const selectedFacility = ref<FacilityOption | null>(null)
const facilitySearch = ref('')
const facilityPage = ref(1)
const facilityTotalPages = ref(0)
const facilityTotal = ref(0)
const facilityReferenceError = ref(false)
const regions = ref<RegionOption[]>([])
const regionReferenceError = ref(false)
const referenceError = ref(false)
const referenceLoaded = ref(false)

let requestId = 0
const STALE_AFTER_MS = 120_000

const hasFilters = computed(() => hasActiveDirectoryFilters(filters))
const emptyState = computed(() => directoryEmptyState(loaded.value, pagination.value.total, hasFilters.value))
// A retained table after a failed refresh, or a snapshot older than the
// freshness window, is presented as stale rather than live.
const staleSource = computed(() =>
  (lastLoadFailed.value && users.value.length > 0)
    || (lastLoadedAt.value !== null && Date.now() - lastLoadedAt.value > STALE_AFTER_MS),
)
const stale = computed(() => Boolean(staleSource.value))
const provinceNames = computed(() => {
  const map = new Map<string, string>()
  for (const region of regions.value) map.set(region.province_code, region.province_name)
  return map
})
const facilityNames = computed(() => new Map(facilities.value.map(item => [item.id, `${item.name} (${item.facility_code})`])))
const regionNames = computed(() => new Map(regions.value.map(item => [
  item.id,
  [item.city_name, item.province_name].filter(Boolean).join(', '),
])))
const facilitiesForFilter = computed(() => [...new Map([
  ...(selectedFacility.value ? [selectedFacility.value] : []),
  ...facilities.value,
].map(item => [item.id, item])).values()])
const referenceUnavailable = computed(() =>
  referenceLoaded.value && facilityTotal.value === 0 && regions.value.length === 0,
)

function scopeLabel(user: DirectoryUser): string {
  if (user.facility?.id) return facilityNames.value.get(user.facility.id) || user.facility.name
  if (user.role.name === 'FACILITY_ADMIN') return user.facility_id ? facilityNames.value.get(user.facility_id) || user.facility_id : '—'
  if (user.role.name === 'DINAS_KESEHATAN') {
    const labels = user.jurisdictions.map(jurisdiction => jurisdiction.level === 'PROVINCE'
      ? (provinceNames.value.get(jurisdiction.province_code) || `Provinsi ${jurisdiction.province_code}`)
      : (jurisdiction.region_id ? regionNames.value.get(jurisdiction.region_id) || jurisdiction.region_id : '—'))
    return labels.length ? labels.join('; ') : '—'
  }
  if (user.role.name === 'FIELD_ENGINEER') return 'Penugasan fasilitas / Facility assignments'
  if (user.region) return [user.region.city_name, user.region.province_name].filter(Boolean).join(', ')
  return 'Nasional / National'
}

function clearMessages() {
  errorState.value = null
}

async function loadUsers(mode: 'initial' | 'refresh' | 'query' = 'query') {
  if (!canRead.value) return
  if (loading.value || refreshing.value) return
  if (offline.value && mode === 'refresh') return
  const id = ++requestId
  clearMessages()
  if (loaded.value) refreshing.value = true
  else loading.value = true
  try {
    const response = await $fetch<Paginated<DirectoryUser>>('/api/v1/users', {
      query: buildUserListQuery({
        ...filters,
        page: page.value,
        pageSize: pageSize.value,
      }),
      retry: 0,
    })
    if (id !== requestId) return
    users.value = response.data
    pagination.value = response.meta.pagination
    loaded.value = true
    lastLoadFailed.value = false
    lastLoadedAt.value = Date.now()
  } catch (cause) {
    if (id !== requestId) return
    errorState.value = mapAdminError(cause)
    lastLoadFailed.value = true
    offline.value = errorState.value.kind === 'OFFLINE'
  } finally {
    if (id === requestId) {
      loading.value = false
      refreshing.value = false
    }
  }
}

function applyFilters() {
  page.value = 1
  loadUsers()
}

function clearFilters() {
  filters.q = ''
  filters.role = ''
  filters.facilityId = ''
  selectedFacility.value = null
  facilitySearch.value = ''
  filters.regionId = ''
  filters.isActive = ''
  filters.sort = '-created_at'
  pageSize.value = 25
  page.value = 1
  searchFacilities(1)
  loadUsers()
}

function rememberSelectedFacility() {
  selectedFacility.value = facilitiesForFilter.value.find(item => item.id === filters.facilityId) || null
}

function changePage(next: number) {
  if (next < 1 || (pagination.value.total_pages > 0 && next > pagination.value.total_pages)) return
  page.value = next
  loadUsers()
}

function changePageSize() {
  page.value = 1
  loadUsers()
}

function toggleSort(field: 'full_name' | 'created_at') {
  filters.sort = filters.sort === field ? `-${field}` : field
  page.value = 1
  loadUsers()
}

function sortState(field: 'full_name' | 'created_at'): 'ascending' | 'descending' | 'none' {
  if (filters.sort === field) return 'ascending'
  if (filters.sort === `-${field}`) return 'descending'
  return 'none'
}

async function loadFacilityPage(pageNumber = 1) {
  const response = await $fetch<Paginated<FacilityOption>>('/api/v1/facilities', {
    query: {
      page: pageNumber,
      page_size: 50,
      ...(facilitySearch.value.trim() ? { q: facilitySearch.value.trim() } : {}),
    },
    retry: 0,
  })
  facilities.value = response.data
  facilityPage.value = response.meta.pagination.page
  facilityTotalPages.value = response.meta.pagination.total_pages
  facilityTotal.value = response.meta.pagination.total
}

async function searchFacilities(pageNumber = 1) {
  try {
    await loadFacilityPage(pageNumber)
    facilityReferenceError.value = false
    referenceError.value = regionReferenceError.value
  } catch {
    facilityReferenceError.value = true
    referenceError.value = true
  }
}

async function loadAllRegionPages() {
  const result: RegionOption[] = []
  let current = 1
  let totalPages = 1
  do {
    const response = await $fetch<Paginated<RegionOption>>('/api/v1/regions', { query: { page: current, page_size: 100 }, retry: 0 })
    result.push(...response.data)
    totalPages = response.meta.pagination.total_pages
    current += 1
  } while (current <= totalPages)
  return result
}

async function loadReferences() {
  if (!canRead.value) return
  facilityReferenceError.value = false
  regionReferenceError.value = false
  referenceError.value = false
  const [facilityResult, regionResult] = await Promise.allSettled([
    loadFacilityPage(1),
    loadAllRegionPages(),
  ])
  if (regionResult.status === 'fulfilled') regions.value = regionResult.value
  else regionReferenceError.value = true
  if (facilityResult.status === 'rejected') facilityReferenceError.value = true
  referenceError.value = facilityReferenceError.value || regionReferenceError.value
  referenceLoaded.value = true
}

onMounted(() => {
  if (typeof navigator !== 'undefined') offline.value = navigator.onLine === false
  if (!canRead.value) return
  loadUsers('initial')
  loadReferences()
})
</script>

<template>
  <section lang="id" class="space-y-6">
    <header class="space-y-2">
      <h1 class="text-2xl font-semibold tracking-tight">Direktori pengguna / <span lang="en">User directory</span></h1>
      <p class="text-sm text-muted-foreground">
        Cari dan kelola akun pengguna IHSS. / <span lang="en">Find and manage IHSS user accounts.</span>
      </p>
      <nav v-if="canRead" class="flex flex-wrap gap-2 text-sm">
        <NuxtLink v-if="canCreate" to="/admin/users/new" class="rounded-md border bg-background px-3 py-2 hover:bg-muted">
          Tambah pengguna / <span lang="en">Add user</span>
        </NuxtLink>
        <NuxtLink v-if="canCreate" to="/admin/users/reconciliations" class="rounded-md border bg-background px-3 py-2 hover:bg-muted">
          Rekonsiliasi / <span lang="en">Reconciliations</span>
        </NuxtLink>
      </nav>
    </header>

    <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-6">
      {{ ADMIN_STATE_MESSAGES.forbidden.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.forbidden.en }}</span>
    </p>

    <template v-else>
      <p v-if="offline" role="status" aria-live="polite" class="sticky top-0 z-10 rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        {{ ADMIN_STATE_MESSAGES.offline.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.offline.en }}</span>
      </p>

      <form class="grid gap-4 rounded-xl border bg-background p-5 sm:grid-cols-2 lg:grid-cols-3" @submit.prevent="applyFilters">
        <div class="space-y-1">
          <label for="user-search" class="text-sm font-medium">Cari nama, username, atau email / <span lang="en">Search name, username, or email</span></label>
          <input id="user-search" v-model="filters.q" type="search" maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
        </div>
        <div class="space-y-1">
          <label for="user-role" class="text-sm font-medium">Peran / <span lang="en">Role</span></label>
          <select id="user-role" v-model="filters.role" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
            <option value="">Semua peran / <span lang="en">All roles</span></option>
            <option v-for="option in ROLE_OPTIONS" :key="option.value" :value="option.value">{{ option.label.id }} / {{ option.label.en }}</option>
          </select>
        </div>
        <div class="space-y-1">
          <label for="user-status" class="text-sm font-medium">Status akun / <span lang="en">Account status</span></label>
          <select id="user-status" v-model="filters.isActive" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
            <option value="">Semua status / <span lang="en">All statuses</span></option>
            <option value="true">Aktif / <span lang="en">Active</span></option>
            <option value="false">Nonaktif / <span lang="en">Inactive</span></option>
          </select>
        </div>
        <div class="space-y-1">
          <label for="user-facility-search" class="text-sm font-medium">Cari fasilitas / <span lang="en">Search facilities</span></label>
          <div class="flex gap-2">
            <input id="user-facility-search" v-model="facilitySearch" type="search" maxlength="100" class="min-w-0 flex-1 rounded-md border bg-background px-3 py-2 text-sm" @keydown.enter.prevent="searchFacilities(1)" />
            <button type="button" class="rounded-md border px-3 py-2 text-sm" :disabled="loading || refreshing" @click="searchFacilities(1)">Cari / <span lang="en">Search</span></button>
          </div>
          <select id="user-facility" v-model="filters.facilityId" @change="rememberSelectedFacility" :disabled="facilityReferenceError" class="mt-2 w-full rounded-md border bg-background px-3 py-2 text-sm disabled:opacity-60">
            <option value="">Semua fasilitas / <span lang="en">All facilities</span></option>
            <option v-for="item in facilitiesForFilter" :key="item.id" :value="item.id">{{ item.name }} ({{ item.facility_code }})</option>
          </select>
          <div class="mt-2 flex items-center justify-between text-xs text-muted-foreground">
            <span>{{ facilityTotal }} fasilitas / <span lang="en">facilities</span> · {{ facilityTotalPages ? facilityPage : 0 }} / {{ facilityTotalPages }}</span>
            <span class="flex gap-2">
              <button id="user-facility-previous" type="button" class="underline disabled:opacity-40" :disabled="facilityPage <= 1 || facilityReferenceError" @click="searchFacilities(facilityPage - 1)">Sebelumnya / <span lang="en">Previous</span></button>
              <button id="user-facility-next" type="button" class="underline disabled:opacity-40" :disabled="facilityPage >= facilityTotalPages || facilityReferenceError" @click="searchFacilities(facilityPage + 1)">Berikutnya / <span lang="en">Next</span></button>
            </span>
          </div>
        </div>
        <div class="space-y-1">
          <label for="user-region" class="text-sm font-medium">Wilayah / <span lang="en">Region</span></label>
          <select id="user-region" v-model="filters.regionId" :disabled="regionReferenceError" class="w-full rounded-md border bg-background px-3 py-2 text-sm disabled:opacity-60">
            <option value="">Semua wilayah / <span lang="en">All regions</span></option>
            <option v-for="item in regions" :key="item.id" :value="item.id">{{ [item.city_name, item.province_name].filter(Boolean).join(', ') }}</option>
          </select>
        </div>
        <div class="space-y-1">
          <label for="user-sort" class="text-sm font-medium">Urutkan / <span lang="en">Sort</span></label>
          <select id="user-sort" v-model="filters.sort" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
            <option v-for="option in USER_SORT_OPTIONS" :key="option.value" :value="option.value">{{ option.label.id }} / {{ option.label.en }}</option>
          </select>
        </div>
        <div class="space-y-1">
          <label for="user-page-size" class="text-sm font-medium">Baris per halaman / <span lang="en">Rows per page</span></label>
          <select id="user-page-size" v-model.number="pageSize" class="w-full rounded-md border bg-background px-3 py-2 text-sm" @change="changePageSize">
            <option v-for="size in USER_PAGE_SIZES" :key="size" :value="size">{{ size }}</option>
          </select>
        </div>
        <div class="flex items-end gap-2">
          <button type="button" class="rounded-md border px-4 py-2 text-sm" @click="clearFilters">
            Hapus filter / <span lang="en">Clear filters</span>
          </button>
          <button type="submit" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground" :disabled="loading || refreshing">
            Terapkan / <span lang="en">Apply</span>
          </button>
        </div>
      </form>

      <p v-if="referenceError || referenceUnavailable" role="status" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        {{ ADMIN_STATE_MESSAGES.referenceUnavailable.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.referenceUnavailable.en }}</span>
        <button v-if="referenceError" type="button" class="ml-1 underline" @click="loadReferences">Coba lagi / <span lang="en">Retry</span></button>
      </p>

      <div class="flex flex-wrap items-center gap-3">
        <button type="button" class="rounded-md border bg-background px-3 py-2 text-sm disabled:opacity-50" :disabled="loading || refreshing || offline" @click="loadUsers('refresh')">
          Muat ulang / <span lang="en">Refresh</span>
        </button>
        <p v-if="refreshing" role="status" aria-live="polite" class="text-sm text-muted-foreground">
          {{ ADMIN_STATE_MESSAGES.refreshing.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.refreshing.en }}</span>
        </p>
        <p v-else-if="lastLoadedAt" class="text-sm text-muted-foreground">
          Diperbarui / <span lang="en">Updated</span>: {{ formatDateTime(lastLoadedAt ? new Date(lastLoadedAt).toISOString() : null, 'id') }}
        </p>
      </div>

      <div v-if="loading" role="status" aria-busy="true" aria-live="polite" class="space-y-2 rounded-xl border bg-background p-5">
        <p class="text-sm text-muted-foreground">{{ ADMIN_STATE_MESSAGES.loading.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.loading.en }}</span></p>
        <div v-for="row in 5" :key="row" class="h-8 animate-pulse rounded bg-muted" />
      </div>

      <div v-if="errorState && errorState.kind === 'FORBIDDEN'" role="alert" class="rounded-xl border bg-background p-6">
        <p class="font-medium">{{ ADMIN_STATE_MESSAGES.forbidden.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.forbidden.en }}</span></p>
        <NuxtLink to="/dashboard" class="mt-2 inline-block text-sm underline">Kembali ke dashboard / <span lang="en">Back to dashboard</span></NuxtLink>
      </div>

      <div v-else-if="errorState" role="alert" class="space-y-2 rounded-xl border bg-background p-6">
        <p class="text-sm text-red-700">{{ ADMIN_STATE_MESSAGES.error.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.error.en }}</span></p>
        <p v-if="errorState.message" class="text-sm text-muted-foreground">{{ errorState.message }}</p>
        <p v-if="errorState.requestId" class="text-xs text-muted-foreground">ID permintaan / <span lang="en">Request ID</span>: {{ errorState.requestId }}</p>
        <p v-if="errorState.kind === 'OFFLINE'" class="text-sm text-amber-800">{{ ADMIN_STATE_MESSAGES.offline.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.offline.en }}</span></p>
        <button type="button" class="rounded-md border px-3 py-2 text-sm" :disabled="offline" @click="loadUsers('refresh')">
          Coba lagi / <span lang="en">Retry</span>
        </button>
      </div>

      <p v-if="stale" role="status" aria-live="polite" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        {{ ADMIN_STATE_MESSAGES.stale.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.stale.en }}</span>
      </p>

      <div v-if="emptyState === 'no-data'" role="status" class="rounded-xl border bg-background p-6">
        <p class="font-medium">{{ ADMIN_STATE_MESSAGES.emptyNoData.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.emptyNoData.en }}</span></p>
        <NuxtLink v-if="canCreate" to="/admin/users/new" class="mt-2 inline-block text-sm underline">
          Tambah pengguna pertama / <span lang="en">Add the first user</span>
        </NuxtLink>
      </div>

      <div v-else-if="emptyState === 'no-results'" role="status" class="rounded-xl border bg-background p-6">
        <p class="font-medium">{{ ADMIN_STATE_MESSAGES.emptyNoResults.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.emptyNoResults.en }}</span></p>
        <button type="button" class="mt-2 rounded-md border px-3 py-2 text-sm" @click="clearFilters">
          Hapus filter / <span lang="en">Clear filters</span>
        </button>
      </div>

      <div v-else-if="users.length" tabindex="0" role="region" aria-label="Direktori pengguna / User directory" class="max-w-full overflow-auto rounded-xl border bg-background">
        <table class="w-full min-w-[1040px] text-left text-sm">
          <caption class="sr-only">Direktori pengguna / User directory</caption>
          <thead class="border-b bg-muted">
            <tr>
              <th scope="col" class="p-3" :aria-sort="sortState('full_name')">
                <button type="button" class="underline-offset-2 hover:underline" @click="toggleSort('full_name')">
                  Nama / <span lang="en">Name</span>
                </button>
              </th>
              <th scope="col" class="p-3">Email</th>
              <th scope="col" class="p-3">Peran / <span lang="en">Role</span></th>
              <th scope="col" class="p-3">Fasilitas atau wilayah / <span lang="en">Facility or jurisdiction</span></th>
              <th scope="col" class="p-3">Status</th>
              <th scope="col" class="p-3" :aria-sort="sortState('created_at')">
                <button type="button" class="underline-offset-2 hover:underline" @click="toggleSort('created_at')">
                  Dibuat / <span lang="en">Created</span>
                </button>
              </th>
              <th scope="col" class="p-3">Diperbarui / <span lang="en">Updated</span></th>
              <th scope="col" class="p-3">Login terakhir / <span lang="en">Last login</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="user in users" :key="user.id" class="border-b last:border-0">
              <th scope="row" class="p-3 font-medium">
                <NuxtLink :to="`/admin/users/${user.id}`" class="underline">{{ user.full_name }}</NuxtLink>
                <span class="block text-xs font-normal text-muted-foreground">{{ user.username }}</span>
              </th>
              <td class="p-3 whitespace-nowrap text-xs">{{ user.email }}</td>
              <td class="p-3">{{ user.role.display_name }}</td>
              <td class="p-3">{{ scopeLabel(user) }}</td>
              <td class="p-3">
                <span class="inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium" :class="user.is_active ? 'bg-green-100 text-green-800' : 'bg-red-100 text-red-800'">
                  {{ user.is_active ? 'Aktif / Active' : 'Nonaktif / Inactive' }}
                </span>
              </td>
              <td class="p-3 whitespace-nowrap">{{ formatDateTime(user.created_at, 'id') }}</td>
              <td class="p-3 whitespace-nowrap">{{ formatDateTime(user.updated_at, 'id') }}</td>
              <td class="p-3 whitespace-nowrap">{{ formatDateTime(user.last_login_at, 'id') }}</td>
            </tr>
          </tbody>
        </table>
      </div>

      <div v-if="loaded && pagination.total > 0" class="flex flex-wrap items-center justify-between gap-3 text-sm">
        <p>
          {{ pagination.total }} pengguna / <span lang="en">users</span> · {{ pagination.total_pages ? pagination.page : 0 }} / {{ pagination.total_pages }}
        </p>
        <div class="flex gap-2">
          <button id="user-previous-page" type="button" class="rounded-md border px-3 py-2 disabled:opacity-50" :disabled="loading || refreshing || page <= 1" @click="changePage(page - 1)">
            Sebelumnya / <span lang="en">Previous</span>
          </button>
          <button id="user-next-page" type="button" class="rounded-md border px-3 py-2 disabled:opacity-50" :disabled="loading || refreshing || page >= pagination.total_pages" @click="changePage(page + 1)">
            Berikutnya / <span lang="en">Next</span>
          </button>
        </div>
      </div>
    </template>
  </section>
</template>
