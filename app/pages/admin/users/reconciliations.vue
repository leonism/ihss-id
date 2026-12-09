<script setup lang="ts">
import { ADMIN_STATE_MESSAGES, formatDateTime, mapAdminError } from '../../../utils/admin-users'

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
const refreshing = ref(false)
const loaded = ref(false)
const lastLoadedAt = ref<number | null>(null)
const errorState = ref<ReturnType<typeof mapAdminError> | null>(null)
const stale = ref(false)
const offline = ref(false)
let inFlight = false

async function loadReconciliations() {
  if (!allowed.value || inFlight) return

  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    offline.value = true
    errorState.value = mapAdminError(new TypeError('offline'))
    stale.value = loaded.value
    loading.value = false
    refreshing.value = false
    return
  }

  inFlight = true
  errorState.value = null
  if (loaded.value) refreshing.value = true
  else loading.value = true

  try {
    const response = await $fetch<{ data: Reconciliation[] }>('/api/v1/users/provisioning-reconciliations', { retry: 0 })
    records.value = response.data
    loaded.value = true
    lastLoadedAt.value = Date.now()
    stale.value = false
    offline.value = false
  } catch (cause) {
    const mapped = mapAdminError(cause)
    errorState.value = mapped
    offline.value = mapped.kind === 'OFFLINE'
    stale.value = loaded.value

    if (mapped.kind === 'FORBIDDEN') {
      records.value = []
      loaded.value = false
      stale.value = false
    }
  } finally {
    inFlight = false
    loading.value = false
    refreshing.value = false
  }
}

function handleOnline() {
  offline.value = false
  if (allowed.value) loadReconciliations()
}

function handleOffline() {
  offline.value = true
  stale.value = loaded.value
  if (!loaded.value) loading.value = false
  errorState.value = mapAdminError(new TypeError('offline'))
}

onMounted(() => {
  if (typeof navigator !== 'undefined') {
    offline.value = navigator.onLine === false
    window.addEventListener('online', handleOnline)
    window.addEventListener('offline', handleOffline)
  }
  loadReconciliations()
})

onBeforeUnmount(() => {
  if (typeof window !== 'undefined') {
    window.removeEventListener('online', handleOnline)
    window.removeEventListener('offline', handleOffline)
  }
})
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-1">
      <h1 class="text-2xl font-semibold tracking-tight">Rekonsiliasi provisioning / <span lang="en">Provisioning reconciliation</span></h1>
      <p class="text-sm text-muted-foreground">Daftar ini hanya dapat dibaca. Jangan kirim ulang undangan sebelum status diperiksa. / <span lang="en">This list is read-only. Do not resend invitations before checking their status.</span></p>
      <p class="text-sm text-muted-foreground">Tindak lanjuti secara manual sesuai prosedur organisasi Anda; halaman ini tidak mengubah atau menyelesaikan rekonsiliasi. / <span lang="en">Follow up manually using your organization's procedures; this page does not change or resolve reconciliations.</span></p>
      <NuxtLink to="/admin/users" class="inline-block text-sm underline">Kembali ke direktori pengguna / <span lang="en">Back to user directory</span></NuxtLink>
    </header>

    <p v-if="!allowed || errorState?.kind === 'FORBIDDEN'" role="alert" class="rounded-xl border bg-background p-6">
      Anda tidak memiliki akses ke rekonsiliasi provisioning. / <span lang="en">You do not have access to provisioning reconciliation.</span>
    </p>
    <template v-else>
      <p v-if="offline" role="status" aria-live="polite" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        {{ ADMIN_STATE_MESSAGES.offline.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.offline.en }}</span>
      </p>

      <div class="flex flex-wrap items-center gap-3">
        <button type="button" class="rounded-md border px-3 py-2 text-sm disabled:opacity-50" :disabled="loading || refreshing || offline" @click="loadReconciliations">
          Muat ulang / <span lang="en">Refresh</span>
        </button>
        <p v-if="refreshing" role="status" aria-live="polite" class="text-sm text-muted-foreground">
          Menyegarkan daftar… / <span lang="en">Refreshing list…</span>
        </p>
        <p v-else-if="lastLoadedAt" class="text-sm text-muted-foreground">
          Terakhir berhasil dimuat / <span lang="en">Last successful refresh</span>: {{ formatDateTime(new Date(lastLoadedAt).toISOString(), 'id') }}
        </p>
      </div>

      <div v-if="loading" role="status" aria-busy="true" aria-live="polite" class="rounded-xl border bg-background p-6">
        <p>Memuat rekonsiliasi… / <span lang="en">Loading reconciliations…</span></p>
        <div class="mt-3 space-y-2">
          <div v-for="row in 3" :key="row" class="h-8 animate-pulse rounded bg-muted" />
        </div>
      </div>

      <div v-if="stale" role="status" aria-live="polite" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        Data yang ditampilkan berasal dari pemuatan terakhir dan mungkin sudah usang. / <span lang="en">The displayed records are from the last successful load and may be stale.</span>
      </div>

      <div v-if="errorState && errorState.kind !== 'FORBIDDEN'" class="space-y-3 rounded-xl border bg-background p-6">
        <p role="alert" class="text-sm text-red-600">{{ ADMIN_STATE_MESSAGES.error.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.error.en }}</span></p>
        <p v-if="errorState.requestId" class="text-xs text-muted-foreground">ID permintaan / <span lang="en">Request ID</span>: {{ errorState.requestId }}</p>
        <p v-if="offline || errorState.kind === 'OFFLINE'" class="text-sm text-amber-800">{{ ADMIN_STATE_MESSAGES.offline.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.offline.en }}</span></p>
        <button type="button" class="rounded-md border px-3 py-2 text-sm" :disabled="offline" @click="loadReconciliations">
          Coba lagi / <span lang="en">Retry</span>
        </button>
      </div>

      <p v-if="loaded && !loading && !refreshing && !errorState && !records.length" role="status" class="rounded-xl border bg-background p-6">
        Tidak ada rekonsiliasi yang memerlukan perhatian. / <span lang="en">No reconciliations need attention.</span>
      </p>

      <div v-if="records.length" tabindex="0" role="region" aria-label="Rekonsiliasi provisioning / Provisioning reconciliation" class="max-w-full overflow-auto rounded-xl border bg-background">
        <table class="w-full min-w-[900px] text-left text-sm">
          <caption class="sr-only">Rekonsiliasi provisioning / <span lang="en">Provisioning reconciliation</span></caption>
          <thead class="border-b bg-muted">
            <tr>
              <th scope="col" class="p-3">Pengguna / <span lang="en">User</span></th>
              <th scope="col" class="p-3">Status</th>
              <th scope="col" class="p-3">Kode kegagalan / <span lang="en">Failure code</span></th>
              <th scope="col" class="p-3">Dibuat / <span lang="en">Created</span></th>
              <th scope="col" class="p-3">Diperbarui / <span lang="en">Updated</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="record in records" :key="record.id" class="border-b last:border-0">
              <th scope="row" class="p-3 font-medium">{{ record.username }}<span class="block font-normal">{{ record.email }}</span></th>
              <td class="p-3">{{ record.state }}</td>
              <td class="p-3">{{ record.failure_code || '—' }}</td>
              <td class="p-3 whitespace-nowrap">{{ formatDateTime(record.created_at, 'id') }}</td>
              <td class="p-3 whitespace-nowrap">{{ formatDateTime(record.updated_at, 'id') }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </template>
  </section>
</template>
