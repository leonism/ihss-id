<script setup lang="ts">
import {
  ADMIN_STATE_MESSAGES,
  createIdempotencyTracker,
  mapAdminError,
  ROLE_OPTIONS,
  validateInviteForm,
} from '../../../utils/admin-users'

type Facility = { id: string; name: string; facility_code: string }
type Region = { id: string; province_code: string; province_name: string; city_name: string | null; district_name?: string | null }
type Paginated<T> = { data: T[]; meta: { pagination: { page: number; page_size: number; total: number; total_pages: number } } }
type Jurisdiction = { level: 'PROVINCE' | 'CITY'; province_code: string; region_id: string | null }

const session = useAuthSession()
const canCreate = computed(() => session.value?.permissions?.includes('user.create') === true)
const isSuperAdmin = computed(() => session.value?.user.is_super_admin === true)

const form = reactive({
  username: '',
  full_name: '',
  email: '',
  phone: '',
  role_name: '',
  facility_id: '',
  assignment_facility_ids: [] as string[],
  jurisdictions: [] as Jurisdiction[],
})
const formRef = ref<HTMLFormElement | null>(null)
const fieldErrors = ref<Record<string, string>>({})
const errorState = ref<ReturnType<typeof mapAdminError> | null>(null)
const formMessage = ref('')
const success = ref(false)
const created = ref<{ id: string; full_name: string } | null>(null)
const warning = ref(false)
const pending = ref(false)
const uncertain = ref(false)
const inProgress = ref(false)
const offline = ref(false)

const facilities = ref<Facility[]>([])
const regions = ref<Region[]>([])
const referenceLoading = ref(false)
const facilityError = ref(false)
const regionError = ref(false)
const referenceLoaded = ref(false)
const selectedFacilities = ref<Facility[]>([])
const facilitySearch = ref('')
const facilityPage = ref(1)
const facilityTotalPages = ref(0)
const facilityTotal = ref(0)
const facilityCatalogueTotal = ref(0)

const recoveryKey = 'ihss-invitation-unresolved'
const tracker = createIdempotencyTracker()

const roleShape = computed(() => {
  if (form.role_name === 'FACILITY_ADMIN') return 'FACILITY'
  if (form.role_name === 'FIELD_ENGINEER') return 'ASSIGNMENTS'
  if (form.role_name === 'DINAS_KESEHATAN') return 'JURISDICTIONS'
  if (form.role_name) return 'NATIONAL'
  return ''
})
const needsFacilities = computed(() => roleShape.value === 'FACILITY' || roleShape.value === 'ASSIGNMENTS')
const needsRegions = computed(() => roleShape.value === 'JURISDICTIONS')
const provinces = computed(() => [...new Map(regions.value.map(region => [region.province_code, region.province_name])).entries()])
const referenceError = computed(() =>
  (needsFacilities.value && facilityError.value) || (needsRegions.value && regionError.value),
)
const referenceUnavailable = computed(() =>
  referenceLoaded.value && ((needsFacilities.value && facilityCatalogueTotal.value === 0) || (needsRegions.value && regions.value.length === 0)),
)
const facilitiesForSelect = computed(() => [...new Map([...selectedFacilities.value, ...facilities.value].map(item => [item.id, item])).values()])
const submitDisabled = computed(() =>
  !canCreate.value
  || pending.value
  || success.value
  || uncertain.value
  || offline.value
  || referenceLoading.value
  || referenceError.value
  || referenceUnavailable.value
  || Boolean(errorState.value?.kind === 'FORBIDDEN'),
)

async function loadReferencePage<T>(
  url: string,
  page: number,
  extra: Record<string, string | number> = {},
  pageSize = 100,
): Promise<Paginated<T>> {
  return await $fetch<Paginated<T>>(url, { query: { page, page_size: pageSize, ...extra }, retry: 0 })
}

async function loadFacilities(page = 1) {
  facilityError.value = false
  const response = await loadReferencePage<Facility>('/api/v1/facilities', page, {
    is_active: 'true',
    ...(facilitySearch.value.trim() ? { q: facilitySearch.value.trim() } : {}),
  }, 50)
  facilities.value = response.data
  facilityPage.value = response.meta.pagination.page
  facilityTotalPages.value = response.meta.pagination.total_pages
  facilityTotal.value = response.meta.pagination.total
  if (page === 1 && !facilitySearch.value.trim()) facilityCatalogueTotal.value = response.meta.pagination.total
}

async function searchFacilities(page = 1) {
  try {
    await loadFacilities(page)
  } catch {
    facilityError.value = true
  }
}

async function loadAllRegions() {
  const rows: Region[] = []
  let page = 1
  let totalPages = 1
  do {
    const response = await loadReferencePage<Region>('/api/v1/regions', page, {}, 100)
    rows.push(...response.data)
    totalPages = response.meta.pagination.total_pages
    page += 1
  } while (page <= totalPages)
  return rows
}

async function loadReferences() {
  if (!canCreate.value) return
  referenceLoading.value = true
  facilityError.value = false
  regionError.value = false
  const [facilityResult, regionResult] = await Promise.allSettled([
    loadFacilities(1),
    loadAllRegions(),
  ])
  if (facilityResult.status === 'rejected') facilityError.value = true
  if (regionResult.status === 'fulfilled') regions.value = regionResult.value
  else regionError.value = true
  referenceLoaded.value = true
  referenceLoading.value = false
}

function rememberFacility(id: string) {
  const selected = facilitiesForSelect.value.find(item => item.id === id)
  if (selected) selectedFacilities.value = [...new Map([...selectedFacilities.value, selected].map(item => [item.id, item])).values()]
}

function toggleFacilityAssignment(id: string, checked: boolean) {
  const selected = facilitiesForSelect.value.find(item => item.id === id)
  if (checked) {
    if (!form.assignment_facility_ids.includes(id)) form.assignment_facility_ids.push(id)
    if (selected) selectedFacilities.value = [...new Map([...selectedFacilities.value, selected].map(item => [item.id, item])).values()]
  } else {
    form.assignment_facility_ids = form.assignment_facility_ids.filter(item => item !== id)
    selectedFacilities.value = selectedFacilities.value.filter(item => item.id !== id || item.id === form.facility_id)
  }
}

function resetScope() {
  fieldErrors.value = { ...fieldErrors.value, facility_id: '', jurisdictions: '' }
  selectedFacilities.value = []
  form.facility_id = ''
  form.assignment_facility_ids = []
  form.jurisdictions = []
}

function toggleJurisdiction(item: Jurisdiction, checked: boolean) {
  form.jurisdictions = form.jurisdictions.filter(existing => !(
    existing.level === item.level
    && (item.level === 'PROVINCE' ? existing.province_code === item.province_code : existing.region_id === item.region_id)
  ))
  if (checked) form.jurisdictions.push(item)
  if (fieldErrors.value.jurisdictions) {
    fieldErrors.value = { ...fieldErrors.value, jurisdictions: '' }
  }
}

function isJurisdictionSelected(item: Jurisdiction): boolean {
  return form.jurisdictions.some(existing => existing.level === item.level
    && (item.level === 'PROVINCE' ? existing.province_code === item.province_code : existing.region_id === item.region_id))
}

async function submit() {
  if (submitDisabled.value) return
  const result = validateInviteForm(form, { isSuperAdmin: isSuperAdmin.value })
  fieldErrors.value = result.errors
  formMessage.value = ''
  errorState.value = null
  if (!result.payload) {
    await nextTick()
    formRef.value?.querySelector<HTMLElement>('[aria-invalid="true"], [data-scope-error="true"]')?.focus()
    return
  }

  const idempotencyKey = tracker.keyFor(result.payload)
  try {
    localStorage.setItem(recoveryKey, idempotencyKey)
  } catch {
    formMessage.value = 'Penyimpanan pemulihan tidak tersedia. Undangan tidak dikirim. / Recovery storage is unavailable. Invitation was not sent.'
    return
  }

  pending.value = true
  try {
    const response = await $fetch<{ data: { id?: string; full_name?: string; warnings?: string[] } }>('/api/v1/users', {
      method: 'POST',
      retry: 0,
      headers: {
        'x-csrf-token': useCookie('ihss_csrf').value || '',
        'Idempotency-Key': idempotencyKey,
      },
      body: result.payload,
    })
    success.value = true
    warning.value = response.data?.warnings?.includes('NO_ACTIVE_ASSIGNMENTS') === true
    created.value = response.data?.id
      ? { id: response.data.id, full_name: response.data.full_name || result.payload.full_name }
      : null
    try {
      localStorage.removeItem(recoveryKey)
    } catch {
      // Success does not depend on local storage.
    }
  } catch (cause) {
    const mapped = mapAdminError(cause)
    errorState.value = mapped
    offline.value = mapped.kind === 'OFFLINE'
    if (mapped.kind === 'OFFLINE' || mapped.kind === 'UNAVAILABLE' || mapped.kind === 'RECONCILIATION_REQUIRED') {
      // The invitation may have been sent. Keep the key and block a new one.
      uncertain.value = true
      formMessage.value = 'Status undangan belum dapat dipastikan. Periksa rekonsiliasi sebelum mencoba lagi. / Invitation status is uncertain. Check reconciliation before trying again.'
    } else if (mapped.kind === 'IN_PROGRESS') {
      inProgress.value = true
      formMessage.value = 'Permintaan masih diproses. Tunggu sebelum memeriksa lagi; jangan membuat undangan baru. / Request is still processing. Wait before checking again; do not create a new invitation.'
    } else if (mapped.kind === 'DUPLICATE') {
      formMessage.value = 'Username atau email sudah digunakan. / Username or email is already in use.'
      try {
        localStorage.removeItem(recoveryKey)
      } catch {
        // Ignore storage errors for a deterministic duplicate outcome.
      }
      tracker.reset()
    } else if (mapped.kind === 'CONFLICT') {
      formMessage.value = 'Permintaan bertentangan dengan data yang ada. Periksa kembali data pengguna. / The request conflicts with existing data. Review the user details.'
    } else {
      formMessage.value = mapped.message || 'Undangan gagal. Periksa data dan coba lagi. / Invitation failed. Check the details and try again.'
    }
  } finally {
    pending.value = false
  }
}

onMounted(() => {
  if (typeof navigator !== 'undefined') offline.value = navigator.onLine === false
  if (!canCreate.value) return
  try {
    if (localStorage.getItem(recoveryKey)) {
      uncertain.value = true
      formMessage.value = 'Status undangan sebelumnya belum dapat dipastikan. Periksa rekonsiliasi sebelum membuat undangan baru. / Previous invitation status is uncertain. Check reconciliation before creating another invitation.'
    }
  } catch {
    uncertain.value = true
    formMessage.value = 'Penyimpanan pemulihan tidak tersedia. / Recovery storage is unavailable.'
  }
  loadReferences()
})
</script>

<template>
  <section class="max-w-3xl space-y-6">
    <header class="space-y-2">
      <NuxtLink to="/admin/users" class="text-sm underline">← Kembali ke pengguna / <span lang="en">Back to users</span></NuxtLink>
      <h1 class="text-2xl font-semibold tracking-tight">Undang pengguna / <span lang="en">Invite user</span></h1>
      <p class="text-sm text-muted-foreground">
        Buat profil aplikasi dan kirim undangan surel melalui Supabase Auth. Kata sandi tidak pernah disimpan di aplikasi ini. /
        <span lang="en">Create the application profile and send an email invitation through Supabase Auth. Passwords are never stored in this application.</span>
      </p>
    </header>

    <p v-if="!canCreate" role="alert" class="rounded-xl border bg-background p-6">
      {{ ADMIN_STATE_MESSAGES.forbidden.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.forbidden.en }}</span>
    </p>

    <template v-else>
      <p v-if="offline" role="status" aria-live="polite" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        {{ ADMIN_STATE_MESSAGES.offline.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.offline.en }}</span>
      </p>

      <div v-if="success" role="status" aria-live="polite" class="space-y-3 rounded-xl border bg-background p-6">
        <p class="font-medium">Undangan berhasil dibuat. / <span lang="en">Invitation created.</span></p>
        <p v-if="warning" class="text-sm text-amber-800">
          Tidak ada penugasan fasilitas aktif. / <span lang="en">No active facility assignments.</span>
        </p>
        <p class="text-sm text-muted-foreground">
          Pengguna harus menyelesaikan tautan undangan dan mengganti kata sandi saat login pertama. /
          <span lang="en">The user must complete the invitation link and change the password on first login.</span>
        </p>
        <div class="flex flex-wrap gap-2">
          <NuxtLink v-if="created" :to="`/admin/users/${created.id}`" class="rounded-md border px-3 py-2 text-sm">Lihat profil / <span lang="en">View profile</span></NuxtLink>
          <NuxtLink to="/admin/users" class="rounded-md border px-3 py-2 text-sm">Kembali ke pengguna / <span lang="en">Back to users</span></NuxtLink>
        </div>
      </div>

      <form v-else ref="formRef" class="space-y-5 rounded-xl border bg-background p-5" novalidate @submit.prevent="submit">
        <div v-if="errorState && errorState.kind === 'FORBIDDEN'" role="alert" class="rounded-lg border border-red-300 bg-red-50 p-3 text-sm text-red-800">
          {{ ADMIN_STATE_MESSAGES.forbidden.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.forbidden.en }}</span>
        </div>
        <div v-else-if="formMessage || errorState" role="alert" class="space-y-1 rounded-lg border border-red-300 bg-red-50 p-3 text-sm text-red-800">
          <p>{{ formMessage || errorState?.message }}</p>
          <p v-if="errorState?.requestId" class="text-xs">ID permintaan / <span lang="en">Request ID</span>: {{ errorState.requestId }}</p>
          <p v-if="errorState?.kind === 'OFFLINE'" class="text-xs">{{ ADMIN_STATE_MESSAGES.offline.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.offline.en }}</span></p>
          <NuxtLink v-if="uncertain || errorState?.kind === 'RECONCILIATION_REQUIRED'" to="/admin/users/reconciliations" class="underline">
            Buka rekonsiliasi / <span lang="en">Open reconciliation</span>
          </NuxtLink>
        </div>

        <fieldset :disabled="pending || uncertain || inProgress" class="space-y-4 disabled:opacity-70">
          <div class="space-y-1">
            <label for="username" class="text-sm font-medium">Username</label>
            <input id="username" v-model="form.username" :aria-invalid="!!fieldErrors.username" :aria-describedby="fieldErrors.username ? 'username-error' : undefined" required minlength="3" maxlength="100" autocomplete="off" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
            <p v-if="fieldErrors.username" id="username-error" class="text-sm text-red-700">{{ fieldErrors.username }}</p>
          </div>
          <div class="space-y-1">
            <label for="full-name" class="text-sm font-medium">Nama lengkap / <span lang="en">Full name</span></label>
            <input id="full-name" v-model="form.full_name" :aria-invalid="!!fieldErrors.full_name" :aria-describedby="fieldErrors.full_name ? 'full-name-error' : undefined" required maxlength="200" autocomplete="name" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
            <p v-if="fieldErrors.full_name" id="full-name-error" class="text-sm text-red-700">{{ fieldErrors.full_name }}</p>
          </div>
          <div class="grid gap-4 sm:grid-cols-2">
            <div class="space-y-1">
              <label for="email" class="text-sm font-medium">Email</label>
              <input id="email" v-model="form.email" :aria-invalid="!!fieldErrors.email" :aria-describedby="fieldErrors.email ? 'email-error' : undefined" required type="email" maxlength="200" autocomplete="email" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
              <p v-if="fieldErrors.email" id="email-error" class="text-sm text-red-700">{{ fieldErrors.email }}</p>
            </div>
            <div class="space-y-1">
              <label for="phone" class="text-sm font-medium">Telepon opsional / <span lang="en">Phone optional</span></label>
              <input id="phone" v-model="form.phone" :aria-invalid="!!fieldErrors.phone" :aria-describedby="fieldErrors.phone ? 'phone-error' : undefined" type="tel" inputmode="tel" maxlength="20" autocomplete="tel" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
              <p v-if="fieldErrors.phone" id="phone-error" class="text-sm text-red-700">{{ fieldErrors.phone }}</p>
            </div>
          </div>
          <div class="space-y-1">
            <label for="role" class="text-sm font-medium">Peran / <span lang="en">Role</span></label>
            <select id="role" v-model="form.role_name" :aria-invalid="!!fieldErrors.role_name" :aria-describedby="fieldErrors.role_name ? 'role-error' : undefined" required class="w-full rounded-md border bg-background px-3 py-2 text-sm" @change="resetScope">
              <option value="">Pilih peran / <span lang="en">Select role</span></option>
              <option v-for="option in ROLE_OPTIONS" :key="option.value" :value="option.value" :disabled="option.value === 'PLATFORM_ADMIN' && !isSuperAdmin">
                {{ option.label.id }} / {{ option.label.en }}
              </option>
            </select>
            <p v-if="fieldErrors.role_name" id="role-error" class="text-sm text-red-700">{{ fieldErrors.role_name }}</p>
            <p v-else-if="!isSuperAdmin" class="text-xs text-muted-foreground">
              Hanya super-admin yang dapat membuat Admin Platform. / <span lang="en">Only a super-admin can create a Platform Admin.</span>
            </p>
          </div>

          <p v-if="referenceLoading" role="status" aria-live="polite" class="text-sm text-muted-foreground">
            Memuat data referensi… / <span lang="en">Loading reference data…</span>
          </p>
          <div v-else-if="referenceError || referenceUnavailable" role="status" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
            {{ ADMIN_STATE_MESSAGES.referenceUnavailable.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.referenceUnavailable.en }}</span>
            <button v-if="referenceError" type="button" class="ml-1 underline" @click="loadReferences">Coba lagi / <span lang="en">Retry</span></button>
          </div>

          <div v-if="needsFacilities" class="space-y-2 rounded-lg border bg-muted/20 p-3">
            <label for="facility-reference-search" class="text-sm font-medium">Cari fasilitas / <span lang="en">Search facilities</span></label>
            <div class="flex flex-wrap gap-2">
              <input id="facility-reference-search" v-model="facilitySearch" type="search" maxlength="100" class="min-w-0 flex-1 rounded-md border bg-background px-3 py-2 text-sm" @keydown.enter.prevent="searchFacilities(1)" />
              <button type="button" class="rounded-md border bg-background px-3 py-2 text-sm" :disabled="referenceLoading" @click="searchFacilities(1)">Cari / <span lang="en">Search</span></button>
            </div>
            <p class="text-xs text-muted-foreground">{{ facilityTotal }} fasilitas / <span lang="en">facilities</span> · {{ facilityTotalPages ? facilityPage : 0 }} / {{ facilityTotalPages }}</p>
            <div class="flex gap-2">
              <button id="facility-previous" type="button" class="rounded-md border bg-background px-3 py-1.5 text-sm disabled:opacity-50" :disabled="referenceLoading || facilityPage <= 1" @click="searchFacilities(facilityPage - 1)">Sebelumnya / <span lang="en">Previous</span></button>
              <button id="facility-next" type="button" class="rounded-md border bg-background px-3 py-1.5 text-sm disabled:opacity-50" :disabled="referenceLoading || facilityPage >= facilityTotalPages" @click="searchFacilities(facilityPage + 1)">Berikutnya / <span lang="en">Next</span></button>
            </div>
          </div>

          <div v-if="roleShape === 'FACILITY'" class="space-y-1">
            <label for="facility" class="text-sm font-medium">Fasilitas / <span lang="en">Facility</span></label>
            <select id="facility" v-model="form.facility_id" @change="rememberFacility(form.facility_id)" :aria-invalid="!!fieldErrors.facility_id" :aria-describedby="fieldErrors.facility_id ? 'facility-error' : undefined" required class="w-full rounded-md border bg-background px-3 py-2 text-sm" :disabled="facilityError || referenceLoading">
              <option value="">Pilih fasilitas / <span lang="en">Select facility</span></option>
              <option v-for="facility in facilitiesForSelect" :key="facility.id" :value="facility.id">{{ facility.name }} ({{ facility.facility_code }})</option>
            </select>
            <p v-if="fieldErrors.facility_id" id="facility-error" class="text-sm text-red-700">{{ fieldErrors.facility_id }}</p>
            <p v-if="!facilityTotal && referenceLoaded" class="text-xs text-muted-foreground">Tidak ada fasilitas aktif yang tersedia. / <span lang="en">No active facilities are available.</span></p>
          </div>

          <fieldset v-if="roleShape === 'ASSIGNMENTS'" class="space-y-2">
            <legend class="text-sm font-medium">Penugasan fasilitas opsional / <span lang="en">Optional facility assignments</span></legend>
            <p v-if="!facilitiesForSelect.length" class="text-sm text-muted-foreground">Tidak ada fasilitas aktif. / <span lang="en">No active facilities.</span></p>
            <label v-for="facility in facilitiesForSelect" :key="facility.id" class="flex items-center gap-2 text-sm">
              <input type="checkbox" :value="facility.id" :checked="form.assignment_facility_ids.includes(facility.id)" @change="toggleFacilityAssignment(facility.id, ($event.target as HTMLInputElement).checked)" />
              {{ facility.name }} ({{ facility.facility_code }})
            </label>
            <p class="text-xs text-muted-foreground">
              Tanpa penugasan, engineer tidak memiliki akses fasilitas. / <span lang="en">Without an assignment, the engineer has no facility access.</span>
            </p>
          </fieldset>

          <fieldset v-if="roleShape === 'JURISDICTIONS'" tabindex="-1" :data-scope-error="!!fieldErrors.jurisdictions" class="space-y-2">
            <legend class="text-sm font-medium">Wilayah / <span lang="en">Jurisdictions</span></legend>
            <p class="text-xs text-muted-foreground">Pilih provinsi atau kota. / <span lang="en">Select provinces or cities.</span></p>
            <p v-if="fieldErrors.jurisdictions" class="text-sm text-red-700">{{ fieldErrors.jurisdictions }}</p>
            <p v-if="!regions.length" class="text-sm text-muted-foreground">Tidak ada wilayah tersedia. / <span lang="en">No regions available.</span></p>
            <label v-for="[code, name] in provinces" :key="code" class="flex items-center gap-2 text-sm">
              <input type="checkbox" :checked="isJurisdictionSelected({ level: 'PROVINCE', province_code: code, region_id: null })" @change="toggleJurisdiction({ level: 'PROVINCE', province_code: code, region_id: null }, ($event.target as HTMLInputElement).checked)" />
              {{ name }} ({{ code }}) · Provinsi
            </label>
            <label v-for="region in regions" :key="region.id" class="flex items-center gap-2 text-sm">
              <input type="checkbox" :checked="isJurisdictionSelected({ level: 'CITY', province_code: region.province_code, region_id: region.id })" @change="toggleJurisdiction({ level: 'CITY', province_code: region.province_code, region_id: region.id }, ($event.target as HTMLInputElement).checked)" />
              {{ [region.city_name, region.district_name].filter(Boolean).join(', ') }}, {{ region.province_name }}
            </label>
          </fieldset>

          <p v-if="roleShape === 'NATIONAL'" class="rounded-lg bg-muted/50 p-3 text-sm">
            Cakupan nasional. Tidak ada fasilitas atau wilayah yang ditetapkan. / <span lang="en">National scope. No facility or jurisdiction is assigned.</span>
          </p>

          <p v-if="fieldErrors.scope" class="text-sm text-red-700">{{ fieldErrors.scope }}</p>

          <div class="flex flex-wrap items-center gap-3 border-t pt-4">
            <button type="submit" :disabled="submitDisabled" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground disabled:opacity-50">
              {{ pending ? 'Mengirim… / Sending…' : 'Kirim undangan / Send invitation' }}
            </button>
            <NuxtLink to="/admin/users" class="text-sm underline">Batal / <span lang="en">Cancel</span></NuxtLink>
          </div>
          <p v-if="pending" role="status" aria-live="polite" class="text-sm text-muted-foreground">
            {{ ADMIN_STATE_MESSAGES.queued.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.queued.en }}</span>
          </p>
        </fieldset>

        <div v-if="inProgress" class="rounded-lg border p-3 text-sm">
          <p>Permintaan sebelumnya masih diproses. Periksa ulang dengan kunci idempotensi yang sama. /
            <span lang="en">The previous request is still processing. Check again with the same idempotency key.</span>
          </p>
          <button type="button" class="mt-2 rounded-md border px-3 py-2" @click="inProgress = false; submit()">Periksa lagi / <span lang="en">Check again</span></button>
        </div>

        <div v-if="uncertain" class="rounded-lg border p-3 text-sm">
          <p>Jangan kirim undangan baru. Selesaikan rekonsiliasi terlebih dahulu, lalu mulai permintaan baru. /
            <span lang="en">Do not send a second invitation. Resolve reconciliation first, then start a new request.</span>
          </p>
        </div>
      </form>
    </template>
  </section>
</template>
