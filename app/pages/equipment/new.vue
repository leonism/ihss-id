<script setup lang="ts">
type Category = { id: string; category_name: string }
type Facility = { id: string; name: string; facility_code: string }
const session = useAuthSession()
const allowed = computed(() => session.value?.permissions?.includes('equipment.create') === true)
const csrf = useCookie<string | null>('ihss_csrf')
const categories = ref<Category[]>([])
const facilities = ref<Facility[]>([])
const facilitySearch = ref('')
const selectedFacility = ref('')
const form = reactive({
  product_code: '',
  serial_number: '',
  product_name: '',
  category_id: '',
  manufacturer: '',
  manufacture_date: '',
  warranty_expiry: '',
  notes: '',
})
const loadingReferences = ref(true)
const submitting = ref(false)
const errorMessage = ref('')
const fieldErrors = reactive<Record<string, string>>({})
const idempotencyKey = ref('')
const idempotencyFingerprint = ref('')

async function loadReferences() {
  loadingReferences.value = true
  errorMessage.value = ''
  try {
    const [categoryResponse, facilityResponse] = await Promise.all([
      $fetch<{ data: Category[] }>('/api/v1/equipment-categories', { query: { page: 1, page_size: 100 }, retry: 0 }),
      $fetch<{ data: Facility[] }>('/api/v1/facilities', { query: { page: 1, page_size: 25 }, retry: 0 }),
    ])
    categories.value = categoryResponse.data
    facilities.value = facilityResponse.data
  } catch {
    errorMessage.value = 'Data referensi tidak dapat dimuat. Periksa akses dan koneksi Anda. / Reference data could not be loaded. Check your access and connection.'
  } finally {
    loadingReferences.value = false
  }
}

async function searchFacilities() {
  try {
    const response = await $fetch<{ data: Facility[] }>('/api/v1/facilities', {
      query: { page: 1, page_size: 25, ...(facilitySearch.value.trim() ? { q: facilitySearch.value.trim() } : {}) },
      retry: 0,
    })
    facilities.value = response.data
  } catch {
    errorMessage.value = 'Pilihan fasilitas tidak dapat dimuat. / Facility options could not be loaded.'
  }
}

function bodyPayload() {
  return {
    product_code: form.product_code.trim(),
    serial_number: form.serial_number.trim(),
    product_name: form.product_name.trim(),
    category_id: form.category_id,
    facility_id: selectedFacility.value || null,
    manufacturer: form.manufacturer.trim() || null,
    manufacture_date: form.manufacture_date || null,
    warranty_expiry: form.warranty_expiry || null,
    notes: form.notes.trim() || null,
  }
}

async function createEquipment() {
  if (!allowed.value || submitting.value || loadingReferences.value) return
  errorMessage.value = ''
  for (const key of Object.keys(fieldErrors)) delete fieldErrors[key]
  const payload = bodyPayload()
  if (!payload.product_code || !payload.serial_number || !payload.product_name || !payload.category_id) {
    errorMessage.value = 'Lengkapi kode produk, nomor seri, nama produk dan kategori. / Complete product code, serial number, product name and category.'
    return
  }
  if (payload.manufacture_date && payload.warranty_expiry && payload.warranty_expiry < payload.manufacture_date) {
    errorMessage.value = 'Tanggal garansi tidak boleh sebelum tanggal produksi. / Warranty expiry cannot precede the manufacture date.'
    return
  }
  const fingerprint = JSON.stringify(payload)
  if (!idempotencyKey.value || idempotencyFingerprint.value !== fingerprint) {
    idempotencyKey.value = crypto.randomUUID()
    idempotencyFingerprint.value = fingerprint
  }
  submitting.value = true
  try {
    const response = await $fetch<{ data: { id: string } }>('/api/v1/equipment', {
      method: 'POST',
      headers: {
        'x-csrf-token': csrf.value || '',
        'Idempotency-Key': idempotencyKey.value,
      },
      body: payload,
      retry: 0,
    })
    await navigateTo('/equipment/' + response.data.id)
  } catch (cause) {
    const value = (cause || {}) as { statusCode?: number; data?: { error?: { code?: string; details?: Array<{ field?: string; message?: string }>; message?: string } } }
    const apiError = value.data?.error
    if (apiError?.code === 'DUPLICATE_RECORD') errorMessage.value = 'Nomor seri sudah terdaftar. / This serial number is already registered.'
    else if (apiError?.code === 'VALIDATION_ERROR') {
      for (const detail of apiError.details || []) {
        if (detail.field) fieldErrors[detail.field] = detail.message || 'Nilai tidak valid / Invalid value'
      }
      errorMessage.value = apiError.message || 'Periksa kembali formulir. / Review the form.'
    } else if (apiError?.code === 'RECONCILIATION_REQUIRED') {
      errorMessage.value = 'Status pembuatan belum dapat dipastikan. Periksa registri sebelum mencoba lagi. / The create outcome is uncertain. Check the registry before retrying.'
    } else if (value.statusCode === 403) errorMessage.value = 'Anda tidak memiliki izin untuk membuat peralatan. / You are not permitted to create equipment.'
    else errorMessage.value = 'Peralatan tidak dapat disimpan. Periksa koneksi lalu coba lagi. / Equipment could not be saved. Check your connection and retry.'
  } finally {
    submitting.value = false
  }
}

onMounted(loadReferences)
</script>

<template>
  <section class="mx-auto max-w-3xl space-y-6">
    <header class="space-y-2">
      <NuxtLink to="/equipment" class="text-sm underline">Kembali ke registri / <span lang="en">Back to registry</span></NuxtLink>
      <h1 class="text-2xl font-semibold tracking-tight">Tambah Peralatan / <span lang="en">Add Equipment</span></h1>
      <p class="text-sm text-muted-foreground">Peralatan baru selalu dimulai pada status PENDING_DELIVERY. Status tidak dapat ditentukan dari formulir. / <span lang="en">New equipment always starts at PENDING_DELIVERY. Status is server-controlled.</span></p>
    </header>
    <p v-if="!allowed" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin untuk membuat peralatan. / <span lang="en">You do not have permission to create equipment.</span></p>
    <div v-else class="rounded-xl border bg-background p-5">
      <p v-if="loadingReferences" role="status" aria-busy="true" class="mb-4">Memuat data kategori dan fasilitas… / <span lang="en">Loading categories and facilities…</span></p>
      <p v-if="errorMessage" role="alert" class="mb-4 rounded-md border border-red-300 p-3 text-sm">{{ errorMessage }}</p>
      <form class="space-y-4" @submit.prevent="createEquipment">
        <div class="grid gap-4 sm:grid-cols-2">
          <label class="space-y-1 text-sm font-medium">Kode produk / <span lang="en">Product code</span>
            <input v-model="form.product_code" maxlength="50" required class="w-full rounded-md border bg-background px-3 py-2">
            <span v-if="fieldErrors.product_code" class="text-xs text-red-700">{{ fieldErrors.product_code }}</span>
          </label>
          <label class="space-y-1 text-sm font-medium">Nomor seri / <span lang="en">Serial number</span>
            <input v-model="form.serial_number" maxlength="100" required class="w-full rounded-md border bg-background px-3 py-2">
            <span v-if="fieldErrors.serial_number" class="text-xs text-red-700">{{ fieldErrors.serial_number }}</span>
          </label>
        </div>
        <label class="block space-y-1 text-sm font-medium">Nama peralatan / <span lang="en">Equipment name</span>
          <input v-model="form.product_name" maxlength="200" required class="w-full rounded-md border bg-background px-3 py-2">
          <span v-if="fieldErrors.product_name" class="text-xs text-red-700">{{ fieldErrors.product_name }}</span>
        </label>
        <div class="grid gap-4 sm:grid-cols-2">
          <label class="space-y-1 text-sm font-medium">Kategori / <span lang="en">Category</span>
            <select v-model="form.category_id" required :disabled="loadingReferences || categories.length === 0" class="w-full rounded-md border bg-background px-3 py-2">
              <option value="">Pilih kategori / Select category</option>
              <option v-for="item in categories" :key="item.id" :value="item.id">{{ item.category_name }}</option>
            </select>
          </label>
          <div class="space-y-1 text-sm font-medium">
            <label for="facility-search">Cari fasilitas (opsional) / <span lang="en">Search facility (optional)</span></label>
            <div class="flex gap-2">
              <input id="facility-search" v-model="facilitySearch" maxlength="100" class="min-w-0 flex-1 rounded-md border bg-background px-3 py-2" @keyup.enter.prevent="searchFacilities">
              <button type="button" class="rounded-md border px-3" :disabled="loadingReferences" @click="searchFacilities">Cari / <span lang="en">Search</span></button>
            </div>
            <select v-model="selectedFacility" class="w-full rounded-md border bg-background px-3 py-2">
              <option value="">Belum ditetapkan / Unassigned</option>
              <option v-for="item in facilities" :key="item.id" :value="item.id">{{ item.name }} ({{ item.facility_code }})</option>
            </select>
          </div>
        </div>
        <label class="block space-y-1 text-sm font-medium">Produsen / <span lang="en">Manufacturer</span>
          <input v-model="form.manufacturer" maxlength="100" class="w-full rounded-md border bg-background px-3 py-2">
        </label>
        <div class="grid gap-4 sm:grid-cols-2">
          <label class="space-y-1 text-sm font-medium">Tanggal produksi / <span lang="en">Manufacture date</span>
            <input v-model="form.manufacture_date" type="date" class="w-full rounded-md border bg-background px-3 py-2">
          </label>
          <label class="space-y-1 text-sm font-medium">Garansi berakhir / <span lang="en">Warranty expiry</span>
            <input v-model="form.warranty_expiry" type="date" class="w-full rounded-md border bg-background px-3 py-2">
          </label>
        </div>
        <label class="block space-y-1 text-sm font-medium">Catatan / <span lang="en">Notes</span>
          <textarea v-model="form.notes" rows="3" maxlength="5000" class="w-full rounded-md border bg-background px-3 py-2" />
        </label>
        <div class="flex flex-wrap justify-end gap-2 border-t pt-4">
          <NuxtLink to="/equipment" class="rounded-md border px-4 py-2 text-sm">Batal / <span lang="en">Cancel</span></NuxtLink>
          <button type="submit" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground" :disabled="submitting || loadingReferences || categories.length === 0">
            {{ submitting ? 'Menyimpan… / Saving…' : 'Simpan peralatan / Save equipment' }}
          </button>
        </div>
      </form>
    </div>
  </section>
</template>
