<script setup lang="ts">
import { EQUIPMENT_TRANSITIONS, EQUIPMENT_REFERENCE_TYPES } from '../../utils/equipment'
type Equipment = {
  id: string
  product_code: string
  serial_number: string
  product_name: string
  category_id: string
  facility_id: string | null
  status: string
  aspak_registered: boolean
  manufacturer: string | null
  manufacture_date: string | null
  warranty_expiry: string | null
  notes: string | null
  updated_at: string
  category: { category_name: string; maintenance_interval_days: number } | null
  facility: { name: string; facility_code: string } | null
  status_history_summary: { total: number; recent: HistoryRow[] }
}
type HistoryRow = {
  id: string
  from_status: string | null
  to_status: string
  reason: string | null
  actor_type: string
  created_at: string
  reference_type?: string | null
  reference_id?: string | null
}
type PageResponse<T> = { data: T[]; meta: { pagination: { page: number; page_size: number; total: number; total_pages: number } } }
type EquipmentCategory = { id: string; category_name: string }
const route = useRoute()
const session = useAuthSession()
const canUpdate = computed(() => session.value?.permissions?.includes('equipment.update') === true)
const canTransition = computed(() => session.value?.permissions?.includes('equipment.status.transition') === true)
const csrf = useCookie<string | null>('ihss_csrf')
const equipment = ref<Equipment | null>(null)
const categories = ref<EquipmentCategory[]>([])
const categoriesUnavailable = ref(false)
const history = ref<HistoryRow[]>([])
const historyPage = ref(1)
const historyPages = ref(0)
const loading = ref(true)
const saving = ref(false)
const transitioning = ref(false)
const errorState = ref<'FORBIDDEN' | 'NOT_FOUND' | 'OFFLINE' | 'ERROR' | null>(null)
const message = ref('')
const requestId = ref<string | null>(null)
const edit = reactive({ product_name: '', manufacturer: '', manufacture_date: '', warranty_expiry: '', category_id: '', notes: '' })
const transition = reactive({ to_status: '', reason: '', reference_type: '', reference_id: '' })

const allowedTransitions = computed(() => equipment.value
  ? [...(EQUIPMENT_TRANSITIONS[equipment.value.status] || [])]
  : [])
const reasonRequired = computed(() => ['UNDER_MAINTENANCE', 'DECOMMISSIONED'].includes(transition.to_status))

function syncEdit(item: Equipment) {
  edit.product_name = item.product_name
  edit.manufacturer = item.manufacturer || ''
  edit.manufacture_date = item.manufacture_date || ''
  edit.warranty_expiry = item.warranty_expiry || ''
  edit.category_id = item.category_id
  edit.notes = item.notes || ''
}

async function loadCategories() {
  if (!canUpdate.value) return
  categoriesUnavailable.value = false
  try {
    const response = await $fetch<{ data: EquipmentCategory[] }>('/api/v1/equipment-categories', {
      query: { page: 1, page_size: 100 },
      retry: 0,
    })
    categories.value = response.data
    if (equipment.value?.category && !categories.value.some(item => item.id === equipment.value?.category_id)) {
      categories.value.unshift({
        id: equipment.value.category_id,
        category_name: equipment.value.category.category_name,
      })
    }
    categoriesUnavailable.value = categories.value.length === 0
  } catch {
    categoriesUnavailable.value = true
    categories.value = equipment.value?.category
      ? [{ id: equipment.value.category_id, category_name: equipment.value.category.category_name }]
      : []
  }
}

async function load() {
  loading.value = true
  errorState.value = null
  message.value = ''
  requestId.value = null
  try {
    const id = encodeURIComponent(String(route.params.id || ''))
    const response = await $fetch<{ data: Equipment }>('/api/v1/equipment/' + id, { retry: 0 })
    equipment.value = response.data
    syncEdit(response.data)
    await loadCategories()
    await loadHistory()
  } catch (cause) {
    const item = (cause || {}) as { statusCode?: number; status?: number; data?: { meta?: { request_id?: string } } }
    const status = item.statusCode ?? item.status ?? null
    errorState.value = status === 403 ? 'FORBIDDEN' : status === 404 ? 'NOT_FOUND' : status === null ? 'OFFLINE' : 'ERROR'
    requestId.value = item.data?.meta?.request_id || null
    equipment.value = null
  } finally {
    loading.value = false
  }
}

async function loadHistory() {
  if (!equipment.value) return
  const response = await $fetch<PageResponse<HistoryRow>>('/api/v1/equipment/' + encodeURIComponent(equipment.value.id) + '/history', {
    query: { page: historyPage.value, page_size: 25 },
    retry: 0,
  })
  history.value = response.data
  historyPages.value = response.meta.pagination.total_pages
}

async function saveChanges() {
  if (!equipment.value || !canUpdate.value || saving.value) return
  saving.value = true
  message.value = ''
  try {
    await $fetch('/api/v1/equipment/' + encodeURIComponent(equipment.value.id), {
      method: 'PATCH',
      headers: { 'x-csrf-token': csrf.value || '', 'If-Match': '"' + equipment.value.updated_at + '"' },
      body: {
        product_name: edit.product_name,
        manufacturer: edit.manufacturer || null,
        manufacture_date: edit.manufacture_date || null,
        warranty_expiry: edit.warranty_expiry || null,
        category_id: edit.category_id,
        notes: edit.notes || null,
      },
      retry: 0,
    })
    message.value = 'Perubahan tersimpan. / Changes saved.'
    await load()
  } catch (cause) {
    const item = (cause || {}) as { statusCode?: number }
    message.value = item.statusCode === 409
      ? 'Data telah berubah. Muat ulang sebelum menyimpan kembali. / The record changed. Reload before saving again.'
      : 'Perubahan tidak dapat disimpan. Periksa data dan koneksi. / Changes could not be saved. Check the data and connection.'
  } finally {
    saving.value = false
  }
}

async function changeStatus() {
  if (!equipment.value || !canTransition.value || transitioning.value || !transition.to_status) return
  transitioning.value = true
  message.value = ''
  try {
    await $fetch('/api/v1/equipment/' + encodeURIComponent(equipment.value.id) + '/status', {
      method: 'POST',
      headers: { 'x-csrf-token': csrf.value || '', 'If-Match': '"' + equipment.value.updated_at + '"' },
      body: {
        to_status: transition.to_status,
        reason: transition.reason || null,
        reference_type: transition.reference_type || null,
        reference_id: transition.reference_id || null,
      },
      retry: 0,
    })
    transition.to_status = ''
    transition.reason = ''
    transition.reference_type = ''
    transition.reference_id = ''
    message.value = 'Status peralatan berhasil diperbarui. / Equipment status updated.'
    await load()
  } catch (cause) {
    const item = (cause || {}) as { statusCode?: number; data?: { error?: { code?: string } } }
    const code = item.data?.error?.code
    message.value = code === 'INVALID_TRANSITION'
      ? 'Perubahan status tidak sesuai alur yang diizinkan. / The transition is not allowed.'
      : item.statusCode === 409
        ? 'Status berubah di tempat lain. Muat ulang sebelum mencoba kembali. / The status changed elsewhere. Reload before retrying.'
        : code === 'BUSINESS_RULE_VIOLATION'
          ? 'Persyaratan tahap atau referensi belum terpenuhi. / Lifecycle requirements or reference are not satisfied.'
          : code === 'FORBIDDEN'
            ? 'Anda tidak memiliki izin untuk mengubah status. / You are not permitted to change the status.'
            : 'Status tidak dapat diperbarui. / Status could not be updated.'
  } finally {
    transitioning.value = false
  }
}

async function changeHistoryPage(next: number) {
  if (next < 1 || next > historyPages.value) return
  historyPage.value = next
  try {
    await loadHistory()
  } catch {
    message.value = 'Riwayat tidak dapat dimuat. / History could not be loaded.'
  }
}

onMounted(load)
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-2">
      <NuxtLink to="/equipment" class="text-sm underline">Kembali ke registri / <span lang="en">Back to registry</span></NuxtLink>
      <h1 class="text-2xl font-semibold tracking-tight">Detail Peralatan / <span lang="en">Equipment Detail</span></h1>
    </header>

    <div v-if="loading" role="status" aria-busy="true" class="rounded-xl border bg-background p-6">Memuat data peralatan… / <span lang="en">Loading equipment…</span></div>
    <div v-else-if="errorState" class="space-y-3 rounded-xl border bg-background p-6">
      <p v-if="errorState === 'FORBIDDEN'" role="alert">Anda tidak memiliki akses ke peralatan ini. / <span lang="en">You do not have access to this equipment.</span></p>
      <p v-else-if="errorState === 'NOT_FOUND'" role="alert">Peralatan tidak ditemukan atau berada di luar cakupan Anda. / <span lang="en">Equipment was not found or is outside your scope.</span></p>
      <p v-else role="alert">Detail peralatan tidak dapat dimuat. / <span lang="en">Equipment details could not be loaded.</span></p>
      <p v-if="requestId" class="text-xs text-muted-foreground">ID permintaan / <span lang="en">Request ID</span>: {{ requestId }}</p>
      <button v-if="errorState === 'OFFLINE' || errorState === 'ERROR'" type="button" class="rounded-md border px-3 py-2 text-sm" @click="load">Coba lagi / <span lang="en">Retry</span></button>
    </div>

    <template v-else-if="equipment">
      <p v-if="message" role="status" aria-live="polite" class="rounded-lg border p-3 text-sm">{{ message }}</p>
      <article class="rounded-xl border bg-background p-5">
        <div class="flex flex-wrap items-start justify-between gap-3 border-b pb-4">
          <div>
            <h2 class="text-xl font-semibold">{{ equipment.product_name }}</h2>
            <p class="text-sm text-muted-foreground">{{ equipment.product_code }} · <span class="font-mono">{{ equipment.serial_number }}</span></p>
          </div>
          <span class="rounded-full border px-3 py-1 text-sm">{{ equipment.status }}</span>
        </div>
        <dl class="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          <div><dt class="text-sm text-muted-foreground">Kategori / <span lang="en">Category</span></dt><dd class="font-medium">{{ equipment.category?.category_name || '—' }}</dd></div>
          <div><dt class="text-sm text-muted-foreground">Fasilitas / <span lang="en">Facility</span></dt><dd class="font-medium">{{ equipment.facility?.name || 'Belum ditetapkan / Unassigned' }}</dd></div>
          <div><dt class="text-sm text-muted-foreground">Produsen / <span lang="en">Manufacturer</span></dt><dd class="font-medium">{{ equipment.manufacturer || '—' }}</dd></div>
          <div><dt class="text-sm text-muted-foreground">Tanggal produksi / <span lang="en">Manufacture date</span></dt><dd class="font-medium">{{ equipment.manufacture_date || '—' }}</dd></div>
          <div><dt class="text-sm text-muted-foreground">Garansi berakhir / <span lang="en">Warranty expiry</span></dt><dd class="font-medium">{{ equipment.warranty_expiry || '—' }}</dd></div>
          <div><dt class="text-sm text-muted-foreground">ASPAK</dt><dd class="font-medium">{{ equipment.aspak_registered ? 'Terdaftar / Registered' : 'Belum terdaftar / Not registered' }}</dd></div>
        </dl>
        <p v-if="equipment.notes" class="mt-4 border-t pt-4 text-sm">{{ equipment.notes }}</p>
      </article>

      <section v-if="canUpdate" class="rounded-xl border bg-background p-5">
        <h2 class="text-lg font-semibold">Perbarui detail / <span lang="en">Update details</span></h2>
        <form class="mt-4 space-y-4" @submit.prevent="saveChanges">
          <div class="grid gap-4 sm:grid-cols-2">
            <label class="space-y-1 text-sm font-medium">Nama peralatan / <span lang="en">Equipment name</span><input v-model="edit.product_name" required maxlength="200" class="w-full rounded-md border bg-background px-3 py-2"></label>
            <label class="space-y-1 text-sm font-medium">Produsen / <span lang="en">Manufacturer</span><input v-model="edit.manufacturer" maxlength="100" class="w-full rounded-md border bg-background px-3 py-2"></label>
            <label class="space-y-1 text-sm font-medium" for="equipment-category">Kategori / <span lang="en">Category</span>
              <select id="equipment-category" v-model="edit.category_id" required :disabled="categoriesUnavailable || categories.length === 0" class="w-full rounded-md border bg-background px-3 py-2">
                <option v-for="item in categories" :key="item.id" :value="item.id">{{ item.category_name }}</option>
              </select>
              <span v-if="categoriesUnavailable" class="text-xs text-muted-foreground">Kategori tidak dapat dimuat. Pilihan kategori dinonaktifkan. / <span lang="en">Category options are unavailable. Category editing is disabled.</span></span>
            </label>
            <label class="space-y-1 text-sm font-medium">Tanggal produksi / <span lang="en">Manufacture date</span><input v-model="edit.manufacture_date" type="date" class="w-full rounded-md border bg-background px-3 py-2"></label>
            <label class="space-y-1 text-sm font-medium">Garansi berakhir / <span lang="en">Warranty expiry</span><input v-model="edit.warranty_expiry" type="date" class="w-full rounded-md border bg-background px-3 py-2"></label>
          </div>
          <label class="block space-y-1 text-sm font-medium">Catatan / <span lang="en">Notes</span><textarea v-model="edit.notes" rows="3" maxlength="5000" class="w-full rounded-md border bg-background px-3 py-2" /></label>
          <div class="flex justify-end"><button type="submit" :disabled="saving" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground">{{ saving ? 'Menyimpan… / Saving…' : 'Simpan perubahan / Save changes' }}</button></div>
        </form>
      </section>

      <section v-if="canTransition" class="rounded-xl border bg-background p-5">
        <h2 class="text-lg font-semibold">Perubahan status / <span lang="en">Status transition</span></h2>
        <p class="mt-1 text-sm text-muted-foreground">Transisi tetap divalidasi oleh aturan database dan gerbang siklus hidup. / <span lang="en">Database lifecycle rules remain authoritative.</span></p>
        <form class="mt-4 space-y-4" @submit.prevent="changeStatus">
          <div class="grid gap-4 sm:grid-cols-2">
            <label class="space-y-1 text-sm font-medium">Status berikutnya / <span lang="en">Next status</span>
              <select v-model="transition.to_status" required class="w-full rounded-md border bg-background px-3 py-2">
                <option value="">Pilih status / Select status</option>
                <option v-for="item in allowedTransitions" :key="item" :value="item">{{ item }}</option>
              </select>
            </label>
            <label class="space-y-1 text-sm font-medium">Tipe referensi (opsional) / <span lang="en">Reference type (optional)</span>
              <select v-model="transition.reference_type" class="w-full rounded-md border bg-background px-3 py-2">
                <option value="">Tidak ada / None</option>
                <option v-for="item in EQUIPMENT_REFERENCE_TYPES" :key="item" :value="item">{{ item }}</option>
              </select>
            </label>
          </div>
          <label class="block space-y-1 text-sm font-medium">ID referensi / <span lang="en">Reference ID</span><input v-model="transition.reference_id" class="w-full rounded-md border bg-background px-3 py-2 font-mono text-xs" placeholder="UUID"></label>
          <label class="block space-y-1 text-sm font-medium">Alasan {{ reasonRequired ? '(wajib / required)' : '(opsional / optional)' }}<textarea v-model="transition.reason" rows="2" maxlength="500" :required="reasonRequired" class="w-full rounded-md border bg-background px-3 py-2" /></label>
          <div class="flex justify-end"><button type="submit" :disabled="transitioning || !allowedTransitions.length" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground">{{ transitioning ? 'Memperbarui… / Updating…' : 'Ubah status / Change status' }}</button></div>
        </form>
      </section>

      <section class="overflow-hidden rounded-xl border bg-background">
        <div class="flex flex-wrap items-center justify-between gap-3 border-b p-4">
          <div><h2 class="text-lg font-semibold">Riwayat status / <span lang="en">Status history</span></h2><p class="text-sm text-muted-foreground">{{ equipment.status_history_summary.total }} perubahan / <span lang="en">transitions</span></p></div>
          <span class="text-xs text-muted-foreground">Append-only / <span lang="en">Immutable history</span></span>
        </div>
        <div v-if="history.length" class="divide-y">
          <article v-for="item in history" :key="item.id" class="grid gap-2 p-4 sm:grid-cols-[1fr_auto]">
            <div><p class="font-medium">{{ item.from_status || '—' }} → {{ item.to_status }}</p><p v-if="item.reason" class="text-sm text-muted-foreground">{{ item.reason }}</p><p v-if="item.reference_type" class="text-xs text-muted-foreground">{{ item.reference_type }} · {{ item.reference_id }}</p></div>
            <div class="text-xs text-muted-foreground sm:text-right"><p>{{ new Date(item.created_at).toLocaleString('id-ID') }}</p><p>{{ item.actor_type }}</p></div>
          </article>
        </div>
        <p v-else class="p-5 text-sm text-muted-foreground">Belum ada perubahan status. / <span lang="en">No status changes yet.</span></p>
        <footer v-if="historyPages > 1" class="flex items-center justify-end gap-2 border-t p-3 text-sm">
          <button type="button" class="rounded-md border px-3 py-1.5" :disabled="historyPage <= 1" @click="changeHistoryPage(historyPage - 1)">Sebelumnya / <span lang="en">Previous</span></button>
          <span>Halaman / Page {{ historyPage }} / {{ historyPages }}</span>
          <button type="button" class="rounded-md border px-3 py-1.5" :disabled="historyPage >= historyPages" @click="changeHistoryPage(historyPage + 1)">Berikutnya / <span lang="en">Next</span></button>
        </footer>
      </section>
    </template>
  </section>
</template>
