<script setup lang="ts">
type Equipment = {
  id: string; product_code: string; serial_number: string; product_name: string; status: string;
  category: { category_name: string } | null
}
type DistributionItem = { id: string; equipment: Equipment | null }
type Distribution = {
  id: string; batch_code: string; resi_number: string; carrier: string | null;
  facility_id: string; dispatch_date: string; estimated_delivery_date: string | null;
  actual_delivery_date: string | null; status: 'ON_DELIVERY' | 'SELESAI';
  receiver_name: string | null; receiver_jabatan: string | null; receiver_phone: string | null;
  receiver_email: string | null; receiver_notes: string | null; receipt_object_path: string | null;
  updated_at: string; facility: { name: string; facility_code: string; address: string | null } | null;
  distribution_items: DistributionItem[]
}
const route = useRoute()
const session = useAuthSession()
const canRead = computed(() => session.value?.permissions?.includes('distribution.read') === true)
const canUpdate = computed(() => session.value?.permissions?.includes('distribution.update') === true)
const canConfirm = computed(() => session.value?.permissions?.includes('distribution.receipt.confirm') === true)
const csrf = useCookie<string | null>('ihss_csrf')
const distribution = ref<Distribution | null>(null)
const loading = ref(true)
const errorState = ref<'FORBIDDEN' | 'NOT_FOUND' | 'OFFLINE' | 'ERROR' | null>(null)
const message = ref('')
const saving = ref(false)
const uploading = ref(false)
const confirming = ref(false)
const receiptFile = ref<File | null>(null)
const receiptFileId = ref('')
const receiptFileName = ref('')
const uploadKey = ref('')
const receiptKey = ref('')
const edit = reactive({ resi_number: '', carrier: '', estimated_delivery_date: '' })
function localDateInput() {
  return new Date(Date.now() - new Date().getTimezoneOffset() * 60000).toISOString().slice(0, 10)
}
const receiver = reactive({
  actual_delivery_date: localDateInput(),
  receiver_name: '', receiver_jabatan: '', receiver_phone: '', receiver_email: '', receiver_notes: '',
})

const itemCount = computed(() => distribution.value?.distribution_items?.length || 0)
const canSubmitReceipt = computed(() => canConfirm.value && distribution.value?.status === 'ON_DELIVERY'
  && (receiptFileId.value || receiptFile.value)
  && receiver.receiver_name.trim().length >= 2
  && receiver.receiver_jabatan.trim().length >= 2
  && receiver.receiver_phone.trim().length >= 6)

function dateLabel(value: string | null) {
  if (!value) return 'Belum tersedia / Not available'
  return new Date(value + 'T00:00:00').toLocaleDateString('id-ID', { dateStyle: 'long' })
}

function syncEdit(item: Distribution) {
  edit.resi_number = item.resi_number
  edit.carrier = item.carrier || ''
  edit.estimated_delivery_date = item.estimated_delivery_date || ''
  receiver.actual_delivery_date = item.actual_delivery_date || localDateInput()
  receiver.receiver_name = item.receiver_name || ''
  receiver.receiver_jabatan = item.receiver_jabatan || ''
  receiver.receiver_phone = item.receiver_phone || ''
  receiver.receiver_email = item.receiver_email || ''
  receiver.receiver_notes = item.receiver_notes || ''
}

async function load() {
  loading.value = true
  errorState.value = null
  try {
    const id = encodeURIComponent(String(route.params.id || ''))
    const response = await $fetch<{ data: Distribution }>('/api/v1/distributions/' + id, { retry: 0 })
    distribution.value = response.data
    syncEdit(response.data)
  } catch (cause) {
    const value = (cause || {}) as { statusCode?: number; status?: number }
    const code = value.statusCode ?? value.status ?? null
    errorState.value = code === 403 ? 'FORBIDDEN' : code === 404 ? 'NOT_FOUND' : code === null ? 'OFFLINE' : 'ERROR'
    distribution.value = null
  } finally {
    loading.value = false
  }
}

async function saveMetadata() {
  if (!distribution.value || !canUpdate.value || saving.value) return
  saving.value = true
  message.value = ''
  try {
    await $fetch('/api/v1/distributions/' + encodeURIComponent(distribution.value.id), {
      method: 'PATCH',
      headers: { 'x-csrf-token': csrf.value || '', 'If-Match': '"' + distribution.value.updated_at + '"' },
      body: {
        resi_number: edit.resi_number,
        carrier: edit.carrier || null,
        estimated_delivery_date: edit.estimated_delivery_date || null,
      },
      retry: 0,
    })
    message.value = 'Informasi pengiriman tersimpan. / Shipment details saved.'
    await load()
  } catch (cause) {
    const value = (cause || {}) as { statusCode?: number }
    message.value = value.statusCode === 409
      ? 'Data telah berubah. Muat ulang sebelum menyimpan. / Record changed. Reload before saving.'
      : 'Perubahan tidak dapat disimpan. / Changes could not be saved.'
  } finally {
    saving.value = false
  }
}

async function uploadReceipt() {
  if (!distribution.value || !receiptFile.value || uploading.value) return
  uploading.value = true
  message.value = ''
  if (!uploadKey.value) uploadKey.value = crypto.randomUUID()
  try {
    const form = new FormData()
    form.append('file', receiptFile.value, receiptFile.value.name)
    const response = await $fetch<{ data: { id: string; file_name: string } }>(
      '/api/v1/distributions/' + encodeURIComponent(distribution.value.id) + '/receipt-file',
      {
        method: 'POST',
        headers: { 'x-csrf-token': csrf.value || '', 'Idempotency-Key': uploadKey.value },
        body: form,
        retry: 0,
      },
    )
    receiptFileId.value = response.data.id
    receiptFileName.value = response.data.file_name
    receiptFile.value = null
    message.value = 'Bukti tanda terima berhasil diunggah. / Receipt evidence uploaded.'
  } catch (cause) {
    const value = (cause || {}) as { statusCode?: number; data?: { error?: { code?: string } } }
    const code = value.data?.error?.code
    message.value = code === 'RECONCILIATION_REQUIRED'
      ? 'Status unggahan belum dapat dipastikan. Jangan mengunggah ulang dengan kunci baru sebelum rekonsiliasi. / Upload outcome is unknown. Do not retry with a new key before reconciliation.'
      : 'Bukti tanda terima gagal diunggah. Periksa format dan ukuran berkas. / Receipt evidence upload failed. Check file type and size.'
  } finally {
    uploading.value = false
  }
}

async function confirmReceipt() {
  if (!distribution.value || !canSubmitReceipt.value || confirming.value) return
  if (!receiptFileId.value) {
    await uploadReceipt()
    if (!receiptFileId.value) return
  }
  confirming.value = true
  message.value = ''
  if (!receiptKey.value) receiptKey.value = crypto.randomUUID()
  try {
    await $fetch('/api/v1/distributions/' + encodeURIComponent(distribution.value.id) + '/receipt', {
      method: 'POST',
      headers: {
        'x-csrf-token': csrf.value || '',
        'Idempotency-Key': receiptKey.value,
        'If-Match': '"' + distribution.value.updated_at + '"',
      },
      body: {
        ...receiver,
        receiver_email: receiver.receiver_email || null,
        receiver_notes: receiver.receiver_notes || null,
        receipt_file_id: receiptFileId.value,
      },
      retry: 0,
    })
    message.value = 'Penerimaan berhasil dikonfirmasi. Peralatan telah tercatat sebagai DELIVERED. / Receipt confirmed. Equipment is now recorded as DELIVERED.'
    await load()
  } catch (cause) {
    const value = (cause || {}) as { statusCode?: number; data?: { error?: { code?: string } } }
    const code = value.data?.error?.code
    message.value = code === 'RECONCILIATION_REQUIRED'
      ? 'Konfirmasi memerlukan rekonsiliasi. Periksa status distribusi sebelum mencoba ulang. / Confirmation requires reconciliation. Check the distribution status before retrying.'
      : code === 'CONFLICT'
        ? 'Distribusi telah berubah. Muat ulang detail sebelum mencoba kembali. / Distribution changed. Reload details before retrying.'
        : 'Tanda terima belum dapat dikonfirmasi. Periksa data dan bukti dokumen. / Receipt could not be confirmed. Check the information and evidence.'
  } finally {
    confirming.value = false
  }
}

async function downloadReceipt() {
  if (!distribution.value) return
  try {
    const response = await $fetch<{ data: { download_url: string } }>(
      '/api/v1/distributions/' + encodeURIComponent(distribution.value.id) + '/receipt/download',
      { retry: 0 },
    )
    window.location.assign(response.data.download_url)
  } catch {
    message.value = 'Dokumen tidak dapat diunduh atau Anda tidak memiliki akses. / The document could not be downloaded or access is denied.'
  }
}

onMounted(() => {
  uploadKey.value = crypto.randomUUID()
  receiptKey.value = crypto.randomUUID()
  load()
})
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-2">
      <NuxtLink to="/distributions" class="text-sm underline">Kembali ke distribusi / <span lang="en">Back to distributions</span></NuxtLink>
      <h1 class="text-2xl font-semibold tracking-tight">Detail distribusi / <span lang="en">Distribution detail</span></h1>
      <p class="text-sm text-muted-foreground">Informasi pengiriman, daftar peralatan, dan tanda terima. / <span lang="en">Shipment information, equipment items, and delivery receipt.</span></p>
    </header>

    <div v-if="loading" role="status" aria-busy="true" class="rounded-xl border bg-background p-6">Memuat distribusi… / <span lang="en">Loading distribution…</span></div>
    <div v-else-if="errorState" class="rounded-xl border bg-background p-6">
      <p v-if="errorState === 'FORBIDDEN'" role="alert">Anda tidak memiliki akses ke distribusi ini. / <span lang="en">You do not have access to this distribution.</span></p>
      <p v-else-if="errorState === 'NOT_FOUND'" role="alert">Distribusi tidak ditemukan. / <span lang="en">Distribution not found.</span></p>
      <p v-else role="alert">Detail distribusi tidak dapat dimuat. / <span lang="en">Distribution details could not be loaded.</span></p>
      <button type="button" class="mt-3 rounded-md border px-3 py-2 text-sm" @click="load">Coba lagi / <span lang="en">Retry</span></button>
    </div>
    <template v-else-if="distribution && canRead">
      <div class="grid gap-4 md:grid-cols-3">
        <div class="rounded-xl border bg-background p-4 md:col-span-2">
          <div class="flex flex-wrap items-start justify-between gap-3">
            <div>
              <p class="text-xs text-muted-foreground">Kode batch / <span lang="en">Batch code</span></p>
              <h2 class="text-xl font-semibold">{{ distribution.batch_code }}</h2>
              <p class="mt-1 text-sm text-muted-foreground">{{ distribution.facility?.name }} · {{ distribution.facility?.facility_code }}</p>
            </div>
            <span class="rounded-full border px-3 py-1 text-xs font-medium">{{ distribution.status }}</span>
          </div>
          <dl class="mt-5 grid gap-4 sm:grid-cols-2">
            <div><dt class="text-xs text-muted-foreground">Nomor resi / Tracking number</dt><dd class="mt-1 font-mono text-sm">{{ distribution.resi_number }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Kurir / Carrier</dt><dd class="mt-1 text-sm">{{ distribution.carrier || 'Belum dicatat / Not recorded' }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Tanggal pengiriman / Dispatch date</dt><dd class="mt-1 text-sm">{{ dateLabel(distribution.dispatch_date) }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Estimasi tiba / Estimated delivery</dt><dd class="mt-1 text-sm">{{ dateLabel(distribution.estimated_delivery_date) }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Tanggal diterima / Actual delivery</dt><dd class="mt-1 text-sm">{{ dateLabel(distribution.actual_delivery_date) }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Jumlah peralatan / Equipment items</dt><dd class="mt-1 text-sm">{{ itemCount }}</dd></div>
          </dl>
        </div>
        <aside class="rounded-xl border bg-background p-4">
          <h2 class="font-semibold">Status pengiriman / <span lang="en">Delivery status</span></h2>
          <ol class="mt-4 space-y-4 text-sm">
            <li class="flex gap-3"><span class="mt-0.5 h-2.5 w-2.5 rounded-full bg-primary"></span><span><strong>Dibuat & dikirim / Dispatched</strong><span class="block text-xs text-muted-foreground">{{ dateLabel(distribution.dispatch_date) }}</span></span></li>
            <li class="flex gap-3"><span class="mt-0.5 h-2.5 w-2.5 rounded-full" :class="distribution.status === 'SELESAI' ? 'bg-primary' : 'bg-muted-foreground'"></span><span><strong>Diterima / Received</strong><span class="block text-xs text-muted-foreground">{{ dateLabel(distribution.actual_delivery_date) }}</span></span></li>
          </ol>
          <p class="mt-4 text-xs text-muted-foreground">Tahapan tracking yang belum terhubung dengan penyedia kurir tidak ditampilkan sebagai status real-time. / <span lang="en">Courier events are not shown as real-time tracking unless a provider integration is available.</span></p>
        </aside>
      </div>

      <div class="space-y-3 rounded-xl border bg-background p-5">
        <h2 class="font-semibold">Daftar peralatan / <span lang="en">Equipment in this shipment</span></h2>
        <div class="overflow-x-auto">
          <table class="w-full min-w-[600px] text-left text-sm">
            <thead class="border-b text-muted-foreground"><tr><th class="py-2 pr-3 font-medium">Nama / Product</th><th class="py-2 pr-3 font-medium">Kode & serial / Code & serial</th><th class="py-2 pr-3 font-medium">Kategori / Category</th><th class="py-2 font-medium">Status</th></tr></thead>
            <tbody class="divide-y">
              <tr v-for="item in distribution.distribution_items" :key="item.id">
                <td class="py-3 pr-3 font-medium">{{ item.equipment?.product_name || '—' }}</td>
                <td class="py-3 pr-3 text-xs"><span class="block">{{ item.equipment?.product_code }}</span><span class="font-mono text-muted-foreground">{{ item.equipment?.serial_number }}</span></td>
                <td class="py-3 pr-3">{{ item.equipment?.category?.category_name || '—' }}</td>
                <td class="py-3"><span class="rounded-full border px-2 py-1 text-xs">{{ item.equipment?.status || '—' }}</span></td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <div v-if="canUpdate && distribution.status === 'ON_DELIVERY'" class="space-y-4 rounded-xl border bg-background p-5">
        <h2 class="font-semibold">Perbarui informasi pengiriman / <span lang="en">Update shipment details</span></h2>
        <form class="grid gap-3 sm:grid-cols-3" @submit.prevent="saveMetadata">
          <div class="space-y-1"><label for="edit-resi" class="text-sm font-medium">Nomor resi / Tracking</label><input id="edit-resi" v-model="edit.resi_number" required maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="space-y-1"><label for="edit-carrier" class="text-sm font-medium">Kurir / Carrier</label><input id="edit-carrier" v-model="edit.carrier" maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="space-y-1"><label for="edit-eta" class="text-sm font-medium">Estimasi tiba / ETA</label><input id="edit-eta" v-model="edit.estimated_delivery_date" type="date" :min="distribution.dispatch_date" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="sm:col-span-3 flex justify-end"><button type="submit" :disabled="saving" class="rounded-md border px-4 py-2 text-sm">{{ saving ? 'Menyimpan…' : 'Simpan perubahan / Save changes' }}</button></div>
        </form>
      </div>

      <div v-if="distribution.status === 'SELESAI'" class="space-y-3 rounded-xl border bg-background p-5">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <h2 class="font-semibold">Tanda terima / <span lang="en">Delivery receipt</span></h2>
          <button v-if="distribution.receipt_object_path" type="button" class="rounded-md border px-3 py-2 text-sm" @click="downloadReceipt">Unduh bukti / <span lang="en">Download evidence</span></button>
        </div>
        <dl class="grid gap-3 sm:grid-cols-2">
          <div><dt class="text-xs text-muted-foreground">Nama penerima / Receiver</dt><dd class="mt-1 text-sm">{{ distribution.receiver_name }}</dd></div>
          <div><dt class="text-xs text-muted-foreground">Jabatan / Position</dt><dd class="mt-1 text-sm">{{ distribution.receiver_jabatan }}</dd></div>
          <div><dt class="text-xs text-muted-foreground">Telepon / Phone</dt><dd class="mt-1 text-sm">{{ distribution.receiver_phone }}</dd></div>
          <div><dt class="text-xs text-muted-foreground">Email</dt><dd class="mt-1 text-sm">{{ distribution.receiver_email || '—' }}</dd></div>
          <div class="sm:col-span-2"><dt class="text-xs text-muted-foreground">Catatan / Notes</dt><dd class="mt-1 whitespace-pre-wrap text-sm">{{ distribution.receiver_notes || '—' }}</dd></div>
        </dl>
      </div>

      <div v-else-if="canConfirm" class="space-y-4 rounded-xl border bg-background p-5">
        <div><h2 class="font-semibold">Konfirmasi tanda terima / <span lang="en">Confirm delivery receipt</span></h2><p class="mt-1 text-sm text-muted-foreground">Gunakan data penerima aktual dan unggah BASTO/tanda terima yang telah ditandatangani. / <span lang="en">Enter the actual recipient details and upload the signed delivery receipt.</span></p></div>
        <form class="grid gap-3 sm:grid-cols-2" @submit.prevent="confirmReceipt">
          <div class="space-y-1"><label for="actual-date" class="text-sm font-medium">Tanggal diterima / Actual receipt date</label><input id="actual-date" v-model="receiver.actual_delivery_date" type="date" :min="distribution.dispatch_date" required class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="space-y-1"><label for="receiver-name" class="text-sm font-medium">Nama penerima / Receiver name</label><input id="receiver-name" v-model="receiver.receiver_name" required maxlength="200" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="space-y-1"><label for="receiver-position" class="text-sm font-medium">Jabatan / Position</label><input id="receiver-position" v-model="receiver.receiver_jabatan" required maxlength="100" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="space-y-1"><label for="receiver-phone" class="text-sm font-medium">Nomor telepon / Phone</label><input id="receiver-phone" v-model="receiver.receiver_phone" required maxlength="20" pattern="[0-9+(). -]{6,20}" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="space-y-1"><label for="receiver-email" class="text-sm font-medium">Email (opsional / optional)</label><input id="receiver-email" v-model="receiver.receiver_email" type="email" maxlength="200" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></div>
          <div class="space-y-1 sm:col-span-2"><label for="receiver-notes" class="text-sm font-medium">Catatan / Notes</label><textarea id="receiver-notes" v-model="receiver.receiver_notes" rows="3" maxlength="2000" class="w-full rounded-md border bg-background px-3 py-2 text-sm"></textarea></div>
          <div class="space-y-2 sm:col-span-2">
            <label for="receipt-file" class="text-sm font-medium">Bukti tanda terima / <span lang="en">Receipt evidence</span> (PDF/JPEG/PNG, maks. 5 MiB)</label>
            <input id="receipt-file" type="file" accept=".pdf,.jpg,.jpeg,.png,application/pdf,image/jpeg,image/png" :disabled="!!receiptFileId" class="block w-full rounded-md border bg-background px-3 py-2 text-sm" @change="receiptFile = ($event.target as HTMLInputElement).files?.[0] || null">
            <p v-if="receiptFileName" class="text-xs text-muted-foreground">Terunggah / Uploaded: {{ receiptFileName }}</p>
            <p v-else-if="receiptFile" class="text-xs text-muted-foreground">Dipilih / Selected: {{ receiptFile.name }} ({{ Math.ceil(receiptFile.size / 1024) }} KiB)</p>
            <p class="text-xs text-muted-foreground">Bukti disimpan di bucket privat. Tautan unduh hanya dibuat untuk pengguna yang berwenang. / <span lang="en">Evidence is stored in a private bucket. Download links are issued only to authorized users.</span></p>
          </div>
          <div class="sm:col-span-2 flex flex-wrap justify-end gap-2">
            <button v-if="receiptFile && !receiptFileId" type="button" :disabled="uploading" class="rounded-md border px-4 py-2 text-sm" @click="uploadReceipt">{{ uploading ? 'Mengunggah…' : 'Unggah bukti / Upload evidence' }}</button>
            <button type="submit" :disabled="!canSubmitReceipt || confirming || uploading" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground disabled:opacity-50">{{ confirming ? 'Mengonfirmasi…' : 'Konfirmasi penerimaan / Confirm receipt' }}</button>
          </div>
        </form>
      </div>

      <p v-if="message" role="status" aria-live="polite" class="rounded-lg border p-3 text-sm">{{ message }}</p>
    </template>
  </section>
</template>
