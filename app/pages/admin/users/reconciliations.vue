<script setup lang="ts">
import { formatDateTime } from '../../../utils/admin-users'

type Reconciliation = {
  id: string
  email: string
  username: string
  state: string
  failure_code: string | null
  created_at: string
  updated_at: string
}

const session = useAuthSession()
const allowed = computed(() => session.value?.permissions?.includes('user.create') === true)
const records = ref<Reconciliation[]>([])
const loading = ref(true)
const loaded = ref(false)
let inFlight = false
const error = ref<'forbidden' | 'unavailable' | ''>('')

async function loadReconciliations() {
  if (!allowed.value || inFlight) return
  inFlight = true
  loading.value = true
  error.value = ''
  try {
    const response = await $fetch<{ data: Reconciliation[] }>('/api/v1/users/provisioning-reconciliations')
    records.value = response.data
    loaded.value = true
  } catch (cause: any) {
    error.value = cause?.statusCode === 403 || cause?.status === 403 ? 'forbidden' : 'unavailable'
    if (error.value === 'forbidden') records.value = []
  } finally {
    inFlight = false
    loading.value = false
  }
}

onMounted(loadReconciliations)
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-1">
      <h1 class="text-2xl font-semibold tracking-tight">Rekonsiliasi provisioning / Provisioning reconciliation</h1>
      <p class="text-sm text-muted-foreground">Daftar ini hanya dapat dibaca. Jangan kirim ulang undangan sebelum status diperiksa. / This list is read-only. Do not resend invitations before checking their status.</p>
      <p class="text-sm text-muted-foreground">Tindak lanjuti secara manual sesuai prosedur organisasi Anda; halaman ini tidak mengubah atau menyelesaikan rekonsiliasi. / Follow up manually using your organization's procedures; this page does not change or resolve reconciliations.</p>
      <NuxtLink to="/admin/users" class="inline-block text-sm underline">Kembali ke direktori pengguna / Back to user directory</NuxtLink>
    </header>

    <p v-if="!allowed || error === 'forbidden'" role="alert" class="rounded-xl border bg-background p-6">Anda tidak memiliki akses ke rekonsiliasi provisioning. / You do not have access to provisioning reconciliation.</p>
    <template v-else>
      <button type="button" class="rounded-md border px-3 py-2 text-sm disabled:opacity-50" :disabled="loading" @click="loadReconciliations">Muat ulang / Refresh</button>
      <div v-if="loading" class="rounded-xl border bg-background p-6">
        <label for="reconciliation-loading">Memuat rekonsiliasi... / Loading reconciliations...</label>
        <progress id="reconciliation-loading" class="ml-2" />
      </div>
      <div v-if="error" class="space-y-3 rounded-xl border bg-background p-6">
        <p role="alert" class="text-sm text-red-600">Daftar rekonsiliasi tidak dapat dimuat. / Unable to load reconciliations.</p>
        <button type="button" class="rounded-md border px-3 py-2 text-sm" @click="loadReconciliations">Coba lagi / Retry</button>
      </div>
      <p v-if="loaded && !loading && !error && !records.length" role="status" class="rounded-xl border bg-background p-6">Tidak ada rekonsiliasi yang memerlukan perhatian. / No reconciliations need attention.</p>
      <div v-if="records.length" tabindex="0" role="region" aria-label="Rekonsiliasi provisioning / Provisioning reconciliation" class="max-w-full overflow-auto rounded-xl border bg-background">
        <table class="w-full min-w-[900px] text-left text-sm">
          <caption class="sr-only">Rekonsiliasi provisioning / Provisioning reconciliation</caption>
          <thead class="border-b bg-muted"><tr><th scope="col" class="p-3">Pengguna / User</th><th scope="col" class="p-3">Status</th><th scope="col" class="p-3">Kode kegagalan / Failure code</th><th scope="col" class="p-3">Dibuat / Created</th><th scope="col" class="p-3">Diperbarui / Updated</th></tr></thead>
          <tbody><tr v-for="record in records" :key="record.id" class="border-b last:border-0"><th scope="row" class="p-3 font-medium">{{ record.username }}<span class="block font-normal">{{ record.email }}</span></th><td class="p-3">{{ record.state }}</td><td class="p-3">{{ record.failure_code || '—' }}</td><td class="p-3 whitespace-nowrap">{{ formatDateTime(record.created_at, 'id') }}</td><td class="p-3 whitespace-nowrap">{{ formatDateTime(record.updated_at, 'id') }}</td></tr></tbody>
        </table>
      </div>
    </template>
  </section>
</template>
