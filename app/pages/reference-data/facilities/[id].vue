<script setup lang="ts">
type FacilityDetail = {
  id: string
  facility_code: string
  name: string
  facility_type: string
  region_id: string
  address: string | null
  phone: string | null
  email: string | null
  aspak_code: string | null
  is_active: boolean
  region: {
    province_name: string
    province_code: string
    city_name: string
    city_code: string | null
    district_name: string | null
    district_code: string | null
  } | null
}

const route = useRoute()
const facility = ref<FacilityDetail | null>(null)
const loading = ref(true)
const errorState = ref<'FORBIDDEN' | 'NOT_FOUND' | 'OFFLINE' | 'ERROR' | null>(null)
const requestId = ref<string | null>(null)

async function loadFacility() {
  loading.value = true
  errorState.value = null
  requestId.value = null
  const id = String(route.params.id || '')

  try {
    const response = await $fetch<{ data: FacilityDetail }>('/api/v1/facilities/' + encodeURIComponent(id), { retry: 0 })
    facility.value = response.data
  } catch (cause) {
    const value = (cause || {}) as {
      statusCode?: number
      status?: number
      data?: { meta?: { request_id?: string } }
    }
    const status = value.statusCode ?? value.status ?? null
    errorState.value = status === 403
      ? 'FORBIDDEN'
      : status === 404
        ? 'NOT_FOUND'
        : status === null
          ? 'OFFLINE'
          : 'ERROR'
    requestId.value = value.data?.meta?.request_id || null
    facility.value = null
  } finally {
    loading.value = false
  }
}

onMounted(loadFacility)
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-2">
      <NuxtLink to="/reference-data" class="text-sm underline">Kembali ke data referensi / <span lang="en">Back to reference data</span></NuxtLink>
      <h1 class="text-2xl font-semibold tracking-tight">Detail Fasilitas / <span lang="en">Facility Detail</span></h1>
      <p class="text-sm text-muted-foreground">Informasi fasilitas sesuai cakupan akses Anda. / <span lang="en">Facility information within your access scope.</span></p>
    </header>

    <div v-if="loading" role="status" aria-busy="true" class="rounded-xl border bg-background p-6">
      Memuat detail fasilitas… / <span lang="en">Loading facility details…</span>
    </div>
    <div v-else-if="errorState" class="space-y-3 rounded-xl border bg-background p-6">
      <p v-if="errorState === 'FORBIDDEN'" role="alert">Anda tidak memiliki izin untuk melihat fasilitas ini. / <span lang="en">You do not have permission to view this facility.</span></p>
      <p v-else-if="errorState === 'NOT_FOUND'" role="alert">Fasilitas tidak ditemukan atau tidak tersedia dalam cakupan Anda. / <span lang="en">The facility was not found or is outside your access scope.</span></p>
      <p v-else role="alert">Detail fasilitas tidak dapat dimuat. / <span lang="en">Facility details could not be loaded.</span></p>
      <p v-if="errorState === 'OFFLINE'" role="status">Periksa koneksi internet Anda. / <span lang="en">Check your internet connection.</span></p>
      <p v-if="requestId" class="text-xs text-muted-foreground">ID permintaan / <span lang="en">Request ID</span>: {{ requestId }}</p>
      <button v-if="errorState === 'OFFLINE' || errorState === 'ERROR'" type="button" class="rounded-md border px-3 py-2 text-sm" @click="loadFacility">
        Coba lagi / <span lang="en">Retry</span>
      </button>
    </div>

    <article v-else-if="facility" class="rounded-xl border bg-background p-5">
      <div class="flex flex-wrap items-start justify-between gap-3 border-b pb-4">
        <div>
          <h2 class="text-xl font-semibold">{{ facility.name }}</h2>
          <p class="text-sm text-muted-foreground">{{ facility.facility_code }} · {{ facility.facility_type }}</p>
        </div>
        <span class="rounded-full border px-3 py-1 text-sm">{{ facility.is_active ? 'Aktif / Active' : 'Nonaktif / Inactive' }}</span>
      </div>
      <dl class="mt-4 grid gap-4 sm:grid-cols-2">
        <div>
          <dt class="text-sm text-muted-foreground">Wilayah / <span lang="en">Region</span></dt>
          <dd class="font-medium">{{ facility.region ? [facility.region.city_name, facility.region.province_name].filter(Boolean).join(', ') : '—' }}</dd>
        </div>
        <div>
          <dt class="text-sm text-muted-foreground">Kode ASPAK / <span lang="en">ASPAK code</span></dt>
          <dd class="font-medium">{{ facility.aspak_code || '—' }}</dd>
        </div>
        <div>
          <dt class="text-sm text-muted-foreground">Alamat / <span lang="en">Address</span></dt>
          <dd class="font-medium">{{ facility.address || '—' }}</dd>
        </div>
        <div>
          <dt class="text-sm text-muted-foreground">Telepon / <span lang="en">Phone</span></dt>
          <dd class="font-medium">{{ facility.phone || '—' }}</dd>
        </div>
        <div>
          <dt class="text-sm text-muted-foreground">Email</dt>
          <dd class="font-medium">{{ facility.email || '—' }}</dd>
        </div>
        <div>
          <dt class="text-sm text-muted-foreground">ID wilayah / <span lang="en">Region ID</span></dt>
          <dd class="break-all font-mono text-sm">{{ facility.region_id }}</dd>
        </div>
      </dl>
    </article>
  </section>
</template>
