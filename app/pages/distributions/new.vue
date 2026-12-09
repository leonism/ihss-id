<script setup lang="ts">
type Facility = { id: string; facility_code: string; name: string; is_active: boolean }
type Equipment = {
  id: string; product_code: string; serial_number: string; product_name: string;
  facility_id: string | null; status: string; category: { category_name: string } | null
}
type DataResponse<T> = { data: T[]; meta?: { pagination?: { total_pages: number } } }

const session = useAuthSession()
const canCreate = computed(() => session.value?.permissions?.includes('distribution.create') === true)
const csrf = useCookie<string | null>('ihss_csrf')
const facilities = ref<Facility[]>([])
const facilitySearch = ref('')
const facilityLoading = ref(false)
const equipment = ref<Equipment[]>([])
const equipmentPage = ref(1)
const equipmentTotalPages = ref(1)
const equipmentLoadingMore = ref(false)
const selected = ref<string[]>([])
const facilityId = ref('')
const batchCode = ref('')
const resi = ref('')
const carrier = ref('')
function localDateInput() {
  return new Date(Date.now() - new Date().getTimezoneOffset() * 60000).toISOString().slice(0, 10)
}
const dispatchDate = ref(localDateInput())
const eta = ref('')
const search = ref('')
const loading = ref(true)
const submitting = ref(false)
const error = ref('')
const key = ref('')

const eligibleEquipment = computed(() => equipment.value.filter(item =>
  item.status === 'PENDING_DELIVERY' && (item.facility_id === null || item.facility_id === facilityId.value),
))
const visibleEquipment = computed(() => {
  const q = search.value.trim().toLowerCase()
  if (!q) return eligibleEquipment.value
  return eligibleEquipment.value.filter(item =>
    [item.product_name, item.product_code, item.serial_number].some(value => value.toLowerCase().includes(q)),
  )
})
const selectedCount = computed(() => selected.value.length)

function toggleEquipment(id: string, checked: boolean) {
  selected.value = checked ? [...new Set([...selected.value, id])] : selected.value.filter(value => value !== id)
}

async function loadReferences() {
  loading.value = true
  error.value = ''
  try {
    const [facilityResponse, equipmentResponse] = await Promise.all([
      $fetch<DataResponse<Facility>>('/api/v1/facilities', { query: { page: 1, page_size: 100, is_active: 'true', sort: 'name' }, retry: 0 }),
      $fetch<DataResponse<Equipment>>('/api/v1/equipment', { query: { page: 1, page_size: 100, status: 'PENDING_DELIVERY', sort: 'serial_number' }, retry: 0 }),
    ])
    facilities.value = facilityResponse.data
    equipment.value = equipmentResponse.data
    equipmentPage.value = 1
    equipmentTotalPages.value = equipmentResponse.meta?.pagination?.total_pages ?? 1
  } catch {
    error.value = 'Data fasilitas atau peralatan tidak tersedia. Muat ulang sebelum membuat batch. / Facility or equipment data is unavailable. Refresh before creating a batch.'
  } finally {
    loading.value = false
  }
}

async function searchFacilities() {
  facilityLoading.value = true
  error.value = ''
  try {
    const response = await $fetch<DataResponse<Facility>>('/api/v1/facilities', {
      query: {
        page: 1,
        page_size: 100,
        is_active: 'true',
        sort: 'name',
        ...(facilitySearch.value.trim() ? { q: facilitySearch.value.trim() } : {}),
      },
      retry: 0,
    })
    facilities.value = response.data
  } catch {
    error.value = 'Pencarian fasilitas gagal. Periksa koneksi lalu coba lagi. / Facility search failed. Check your connection and retry.'
  } finally {
    facilityLoading.value = false
  }
}

async function loadMoreEquipment() {
  if (equipmentLoadingMore.value || equipmentPage.value >= equipmentTotalPages.value) return
  equipmentLoadingMore.value = true
  error.value = ''
  try {
    const nextPage = equipmentPage.value + 1
    const response = await $fetch<DataResponse<Equipment>>('/api/v1/equipment', {
      query: { page: nextPage, page_size: 100, status: 'PENDING_DELIVERY', sort: 'serial_number' },
      retry: 0,
    })
    const ids = new Set(equipment.value.map(item => item.id))
    equipment.value = [...equipment.value, ...response.data.filter(item => !ids.has(item.id))]
    equipmentPage.value = nextPage
    equipmentTotalPages.value = response.meta?.pagination?.total_pages ?? nextPage
  } catch {
    error.value = 'Data peralatan lanjutan tidak dapat dimuat. Coba lagi. / Additional equipment could not be loaded. Retry.'
  } finally {
    equipmentLoadingMore.value = false
  }
}

async function submit() {
  if (!canCreate.value || submitting.value || !facilityId.value || selected.value.length === 0) return
  submitting.value = true
  error.value = ''
  if (!key.value) key.value = crypto.randomUUID()
  try {
    const response = await $fetch<{ data: { id: string } }>('/api/v1/distributions', {
      method: 'POST',
      headers: { 'x-csrf-token': csrf.value || '', 'Idempotency-Key': key.value },
      body: {
        batch_code: batchCode.value,
        resi_number: resi.value,
        carrier: carrier.value || null,
        facility_id: facilityId.value,
        dispatch_date: dispatchDate.value,
        estimated_delivery_date: eta.value || null,
        equipment_ids: selected.value,
      },
      retry: 0,
    })
    await navigateTo('/distributions/' + response.data.id)
  } catch (cause) {
    const value = (cause || {}) as { statusCode?: number; data?: { error?: { code?: string; message?: string } } }
    const code = value.data?.error?.code
    error.value = code === 'DUPLICATE_RECORD'
      ? 'Kode batch sudah digunakan. Gunakan kode yang berbeda. / Batch code already exists. Choose another code.'
      : code === 'BUSINESS_RULE_VIOLATION'
        ? 'Satu atau lebih peralatan tidak lagi memenuhi syarat. Muat ulang daftar. / One or more equipment items are no longer eligible. Refresh the list.'
        : code === 'IN_PROGRESS' || code === 'RECONCILIATION_REQUIRED'
          ? 'Permintaan masih diproses atau memerlukan rekonsiliasi. Jangan membuat batch baru dengan kunci berbeda. / The request is processing or requires reconciliation. Do not retry with a new key.'
          : 'Distribusi tidak dapat dibuat. Periksa data dan coba lagi dengan kunci permintaan yang sama. / Distribution could not be created. Review the data and retry with the same request key.'
  } finally {
    submitting.value = false
  }
}

onMounted(() => {
  key.value = crypto.randomUUID()
  loadReferences()
})
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-2">
      <NuxtLink to="/distributions" class="text-sm underline">Kembali ke distribusi / <span lang="en">Back to distributions</span></NuxtLink>
      <h1 class="text-2xl font-semibold tracking-tight">Buat batch distribusi / <span lang="en">Create distribution batch</span></h1>
      <p class="text-sm text-muted-foreground">Pilih fasilitas tujuan dan peralatan yang siap dikirim. / <span lang="en">Choose a destination facility and equipment ready for dispatch.</span></p>
    </header>

    <p v-if="!canCreate" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin membuat distribusi. / <span lang="en">You do not have permission to create distributions.</span></p>
    <div v-else-if="loading" role="status" aria-busy="true" class="rounded-xl border bg-background p-6">Memuat data referensi… / <span lang="en">Loading reference data…</span></div>
    <form v-else class="space-y-6" @submit.prevent="submit">
      <div class="grid gap-4 rounded-xl border bg-background p-5 md:grid-cols-2">
        <div class="space-y-2 md:col-span-2">
          <label for="facility-search" class="text-sm font-medium">Cari fasilitas berdasarkan nama atau kode / <span lang="en">Find facility by name or code</span></label>
          <div class="flex flex-wrap gap-2">
            <input id="facility-search" v-model="facilitySearch" maxlength="100" class="min-w-0 flex-1 rounded-md border bg-background px-3 py-2 text-sm" placeholder="Nama fasilitas / facility code">
            <button type="button" :disabled="facilityLoading" class="rounded-md border px-3 py-2 text-sm" @click="searchFacilities">{{ facilityLoading ? 'Mencari…' : 'Cari fasilitas / Search facilities' }}</button>
          </div>
          <label for="facility" class="text-sm font-medium">Fasilitas tujuan / <span lang="en">Destination facility</span></label>
          <select id="facility" v-model="facilityId" required class="w-full rounded-md border bg-background px-3 py-2 text-sm">
            <option value="" disabled>Pilih fasilitas / Select facility</option>
            <option v-for="facility in facilities" :key="facility.id" :value="facility.id">{{ facility.name }} ({{ facility.facility_code }})</option>
          </select>
          <p class="text-xs text-muted-foreground">Hasil menampilkan hingga 100 fasilitas aktif. Gunakan pencarian untuk mempersempit daftar. / <span lang="en">Up to 100 active facilities are shown. Search to narrow the list.</span></p>
        </div>
        <div class="space-y-1">
          <label for="batch-code" class="text-sm font-medium">Kode batch / <span lang="en">Batch code</span></label>
          <input id="batch-code" v-model="batchCode" required maxlength="50" pattern="[A-Za-z0-9][A-Za-z0-9._/-]*" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
        </div>
        <div class="space-y-1">
          <label for="resi" class="text-sm font-medium">Nomor resi / <span lang="en">Tracking number</span></label>
          <input id="resi" v-model="resi" required maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
        </div>
        <div class="space-y-1">
          <label for="carrier" class="text-sm font-medium">Kurir / <span lang="en">Carrier</span></label>
          <input id="carrier" v-model="carrier" maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
        </div>
        <div class="space-y-1">
          <label for="dispatch-date" class="text-sm font-medium">Tanggal pengiriman / <span lang="en">Dispatch date</span></label>
          <input id="dispatch-date" v-model="dispatchDate" type="date" required class="w-full rounded-md border bg-background px-3 py-2 text-sm">
        </div>
        <div class="space-y-1">
          <label for="eta" class="text-sm font-medium">Estimasi tiba / <span lang="en">Estimated delivery</span></label>
          <input id="eta" v-model="eta" type="date" :min="dispatchDate" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
        </div>
      </div>

      <div class="space-y-3 rounded-xl border bg-background p-5">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 class="font-semibold">Pilih peralatan / <span lang="en">Select equipment</span></h2>
            <p class="text-sm text-muted-foreground">{{ eligibleEquipment.length }} tersedia / <span lang="en">eligible</span>, {{ selectedCount }} dipilih / <span lang="en">selected</span></p>
          </div>
          <input v-model="search" type="search" maxlength="100" aria-label="Cari peralatan / Search equipment" placeholder="Cari nama, kode, serial…" class="w-full rounded-md border bg-background px-3 py-2 text-sm sm:max-w-xs">
        </div>
        <p v-if="!facilityId" class="text-sm text-muted-foreground">Pilih fasilitas tujuan terlebih dahulu untuk menyaring peralatan. / <span lang="en">Select a destination facility first to filter eligible equipment.</span></p>
        <p v-else-if="eligibleEquipment.length === 0" class="rounded-lg border p-4 text-sm text-muted-foreground">Tidak ada peralatan PENDING_DELIVERY yang cocok dengan fasilitas ini. / <span lang="en">No PENDING_DELIVERY equipment is eligible for this facility.</span></p>
        <div v-else class="max-h-[420px] overflow-y-auto divide-y rounded-lg border">
          <label v-for="item in visibleEquipment" :key="item.id" class="flex cursor-pointer items-start gap-3 p-3 hover:bg-muted/30">
            <input type="checkbox" :checked="selected.includes(item.id)" class="mt-1" @change="toggleEquipment(item.id, ($event.target as HTMLInputElement).checked)">
            <span class="min-w-0 flex-1">
              <span class="block text-sm font-medium">{{ item.product_name }}</span>
              <span class="block text-xs text-muted-foreground">{{ item.product_code }} · {{ item.serial_number }} · {{ item.category?.category_name || '—' }}</span>
              <span v-if="item.facility_id" class="block text-xs text-muted-foreground">Sudah dialokasikan ke fasilitas tujuan / <span lang="en">Preassigned to destination</span></span>
            </span>
            <span class="rounded-full border px-2 py-1 text-xs">{{ item.status }}</span>
          </label>
        </div>
        <button v-if="equipmentPage < equipmentTotalPages" type="button" :disabled="equipmentLoadingMore" class="rounded-md border px-3 py-2 text-sm" @click="loadMoreEquipment">{{ equipmentLoadingMore ? 'Memuat…' : 'Muat lebih banyak peralatan / Load more equipment' }}</button>
        <p class="text-xs text-muted-foreground">Batas maksimum 100 peralatan per batch. Peralatan yang telah dikirim tidak dapat dimasukkan ke batch lain. / <span lang="en">Maximum 100 equipment items per batch. Dispatched equipment cannot be assigned to another batch.</span></p>
      </div>

      <p v-if="error" role="alert" class="rounded-lg border border-red-300 bg-red-50 p-3 text-sm text-red-900">{{ error }}</p>
      <div class="flex flex-wrap items-center justify-end gap-3">
        <NuxtLink to="/distributions" class="rounded-md border px-4 py-2 text-sm">Batal / <span lang="en">Cancel</span></NuxtLink>
        <button type="submit" :disabled="submitting || !facilityId || selectedCount === 0" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground disabled:opacity-50">
          {{ submitting ? 'Menyimpan… / Saving…' : 'Buat batch pengiriman / Create shipment batch' }}
        </button>
      </div>
    </form>
  </section>
</template>
