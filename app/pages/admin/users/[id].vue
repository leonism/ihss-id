<script setup lang="ts">
import {
  ADMIN_STATE_MESSAGES,
  formatDateTime,
  mapAdminError,
  requiresAtomicRoleAndScope,
  ROLE_LABELS,
  ROLE_OPTIONS,
  scopeShapeForRole,
  validateAdministrativeReason,
  validateProfileUpdate,
} from '../../../utils/admin-users'

type Jurisdiction = { id?: string; level: 'PROVINCE' | 'CITY'; province_code: string; region_id: string | null; is_active?: boolean }
type FacilityAssignment = { id: string; facility_id: string; is_active: boolean; assigned_at: string }
type AdminUser = {
  id: string
  username: string
  full_name: string
  email: string
  phone: string | null
  role: { id: string; name: string; display_name: string }
  facility_id: string | null
  region_id: string | null
  is_active: boolean
  is_first_login: boolean
  is_super_admin: boolean
  last_login_at: string | null
  created_at: string
  updated_at: string
  jurisdictions: Jurisdiction[]
  facility_assignments: FacilityAssignment[]
}
type Facility = { id: string; name: string; facility_code: string; is_active: boolean }
type Region = { id: string; province_code: string; province_name: string; city_name: string | null; district_name: string | null }
type Paginated<T> = { data: T[]; meta: { pagination: { page: number; page_size: number; total: number; total_pages: number } } }

const route = useRoute()
const session = useAuthSession()
const userId = computed(() => String(route.params.id || ''))

const canRead = computed(() => session.value?.permissions?.includes('user.read') === true)
const canUpdate = computed(() => session.value?.permissions?.includes('user.update') === true)
const canAssignRole = computed(() => session.value?.permissions?.includes('user.role.assign') === true)
const canAssignScope = computed(() => session.value?.permissions?.includes('user.scope.assign') === true)
const canDeactivate = computed(() => session.value?.permissions?.includes('user.deactivate') === true)
const isSuperAdmin = computed(() => session.value?.user.is_super_admin === true)
const isSelf = computed(() => session.value?.user.id === userId.value)
const canEditAdministration = computed(() => !isSelf.value && (canAssignRole.value || canAssignScope.value))
const canEditProfile = computed(() => canUpdate.value && !isSelf.value)

const user = ref<AdminUser | null>(null)
const etag = ref('')
const loaded = ref(false)
const loading = ref(false)
const refreshing = ref(false)
const errorState = ref<ReturnType<typeof mapAdminError> | null>(null)
const notFound = ref(false)
const offline = ref(false)
const stale = ref(false)
const notice = ref('')
const noticeKind = ref<'success' | 'warning'>('success')

const profileForm = reactive({ full_name: '', phone: '' })
const profileErrors = ref<Record<string, string>>({})
const profileSaving = ref(false)
const profileConflict = ref<{ server: AdminUser; local: { full_name: string; phone: string } } | null>(null)

const scopeForm = reactive({
  role_name: '',
  facility_id: '',
  assignment_facility_ids: [] as string[],
  jurisdictions: [] as { level: 'PROVINCE' | 'CITY'; province_code: string; region_id: string | null }[],
  reason: '',
})
const scopeErrors = ref<Record<string, string>>({})
const scopeSaving = ref(false)
const scopeConflict = ref<{ server: AdminUser; local: unknown } | null>(null)

const lifecycleAction = ref<'deactivate' | 'reactivate' | null>(null)
const lifecycleReason = ref('')
const lifecycleError = ref('')
const lifecycleSaving = ref(false)
const conflictPending = ref(false)

const facilities = ref<Facility[]>([])
const selectedFacilities = ref<Facility[]>([])
const regions = ref<Region[]>([])
const referencesReady = ref(false)
const facilityError = ref(false)
const regionError = ref(false)
const facilitySearch = ref('')
const facilityPage = ref(1)
const facilityTotalPages = ref(0)
const facilityTotal = ref(0)
let requestId = 0

const scopeShape = computed(() => scopeShapeForRole(scopeForm.role_name || user.value?.role.name || ''))
const provinces = computed(() => [...new Map(regions.value.map(region => [region.province_code, region.province_name])).entries()])
const provinceNames = computed(() => new Map(provinces.value))
const facilitiesForPicker = computed(() => [...new Map([
  ...selectedFacilities.value,
  ...facilities.value,
].map(item => [item.id, item])).values()])
const scopeReferenceUnavailable = computed(() =>
  ((scopeShape.value === 'FACILITY' || scopeShape.value === 'ASSIGNMENTS') && facilityError.value)
  || (scopeShape.value === 'JURISDICTIONS' && regionError.value),
)
const roleLabel = computed(() => {
  const role = user.value?.role.name as keyof typeof ROLE_LABELS | undefined
  return role && ROLE_LABELS[role] ? `${ROLE_LABELS[role].id} / ${ROLE_LABELS[role].en}` : (user.value?.role.display_name || '')
})
const scopeShapeLabel = computed(() => {
  if (!user.value) return ''
  const shape = scopeShapeForRole(user.value.role.name)
  if (shape === 'FACILITY') return 'Fasilitas / Facility'
  if (shape === 'ASSIGNMENTS') return 'Penugasan fasilitas / Facility assignments'
  if (shape === 'JURISDICTIONS') return 'Wilayah / Jurisdictions'
  return 'Nasional / National'
})
const typeSummary = computed(() => scopeShapeLabel.value)
const jurisdictionSummary = computed(() => {
  if (!user.value) return '—'
  const active = user.value.jurisdictions.filter(item => item.is_active !== false)
  if (!active.length) return '—'
  return active.map(item => item.level === 'PROVINCE'
    ? (provinceNames.value.get(item.province_code) || `Provinsi ${item.province_code}`)
    : (regions.value.find(region => region.id === item.region_id)?.city_name || item.region_id || '—')).join('; ')
})
const assignmentSummary = computed(() => {
  const active = (user.value?.facility_assignments || []).filter(item => item.is_active)
  if (!active.length) return '—'
  return active.map(item => facilitiesForPicker.value.find(facility => facility.id === item.facility_id)?.name || item.facility_id).join('; ')
})
const roleChanged = computed(() => Boolean(user.value && scopeForm.role_name && scopeForm.role_name !== user.value.role.name))
const scopeChanged = computed(() => {
  if (!user.value) return false
  const activeAssignments = user.value.facility_assignments.filter(item => item.is_active).map(item => item.facility_id).sort()
  const activeJurisdictions = user.value.jurisdictions
    .filter(item => item.is_active !== false)
    .map(item => item.level === 'PROVINCE' ? `P:${item.province_code}` : `C:${item.region_id}`)
    .sort()
  const formJurisdictions = scopeForm.jurisdictions
    .map(item => item.level === 'PROVINCE' ? `P:${item.province_code}` : `C:${item.region_id}`)
    .sort()
  return (user.value.facility_id || '') !== scopeForm.facility_id
    || JSON.stringify(activeAssignments) !== JSON.stringify([...scopeForm.assignment_facility_ids].sort())
    || JSON.stringify(activeJurisdictions) !== JSON.stringify(formJurisdictions)
})
const administrationDisabledReason = computed(() => {
  if (isSelf.value) return 'Administrator tidak dapat mengubah peran, cakupan, atau status akunnya sendiri. / An administrator cannot change their own role, scope, or account status.'
  if (scopeReferenceUnavailable.value) return ADMIN_STATE_MESSAGES.referenceUnavailable.id + ' / ' + ADMIN_STATE_MESSAGES.referenceUnavailable.en
  return ''
})

function setNotice(message: string, kind: 'success' | 'warning' = 'success') {
  notice.value = message
  noticeKind.value = kind
}

function applyUser(next: AdminUser) {
  user.value = next
  profileForm.full_name = next.full_name
  profileForm.phone = next.phone || ''
}

function applyScope(user: AdminUser) {
  scopeForm.role_name = user.role.name
  scopeForm.facility_id = user.facility_id || ''
  scopeForm.assignment_facility_ids = user.facility_assignments.filter(item => item.is_active).map(item => item.facility_id)
  scopeForm.jurisdictions = user.jurisdictions
    .filter(item => item.is_active !== false)
    .map(item => ({ level: item.level, province_code: item.province_code, region_id: item.region_id }))
}

async function loadUser(mode: 'initial' | 'refresh' = 'initial') {
  if (!canRead.value) return
  if (loading.value || refreshing.value) return
  const id = ++requestId
  errorState.value = null
  notFound.value = false
  if (loaded.value) refreshing.value = true
  else loading.value = true
  try {
    const response = await $fetch.raw<{ success: boolean; data: AdminUser }>(`/api/v1/users/${userId.value}`, { retry: 0 })
    if (id !== requestId) return
    const next = response._data?.data
    const nextEtag = response.headers.get('etag') || ''
    if (!next || !nextEtag) {
      errorState.value = { ...mapAdminError(new Error('incomplete')), kind: 'ERROR' }
      return
    }
    offline.value = false
    if (conflictPending.value) {
      setNotice('Muat ulang data server untuk meninjau perubahan lokal. / Reload server state to review local edits.', 'warning')
      return
    }
    applyUser(next)
    applyScope(next)
    etag.value = nextEtag
    loaded.value = true
    stale.value = false
  } catch (cause) {
    if (id !== requestId) return
    stale.value = loaded.value
    const mapped = mapAdminError(cause)
    if (mapped.status === 404) {
      notFound.value = true
      errorState.value = null
    } else {
      errorState.value = mapped
      offline.value = mapped.kind === 'OFFLINE'
    }
  } finally {
    if (id === requestId) {
      loading.value = false
      refreshing.value = false
    }
  }
}

function csrfHeader() {
  return useCookie('ihss_csrf').value || ''
}

async function saveProfile() {
  if (!canEditProfile.value || !user.value || profileSaving.value || conflictPending.value) return
  profileErrors.value = validateProfileUpdate({ full_name: profileForm.full_name, phone: profileForm.phone })
  profileConflict.value = null
  if (Object.keys(profileErrors.value).length) return

  profileSaving.value = true
  try {
    const response = await $fetch.raw<{ success: boolean; data: AdminUser }>(`/api/v1/users/${userId.value}`, {
      method: 'PATCH',
      retry: 0,
      headers: { 'If-Match': etag.value, 'x-csrf-token': csrfHeader() },
      body: { full_name: profileForm.full_name.trim(), phone: profileForm.phone.trim() || null },
    })
    const nextEtag = response.headers.get('etag') || ''
    if (nextEtag) etag.value = nextEtag
    setNotice('Profil berhasil diperbarui. / Profile updated.')
    await loadUser('refresh')
  } catch (cause) {
    const mapped = mapAdminError(cause)
    if (mapped.kind === 'CONFLICT') {
      conflictPending.value = true
      const latest = await fetchLatestUser()
      if (latest) {
        profileConflict.value = { server: latest, local: { full_name: profileForm.full_name, phone: profileForm.phone } }
        setNotice('Profil di server telah berubah. Muat ulang sebelum menyimpan kembali. / The server profile has changed. Reload before saving again.', 'warning')
      } else {
        setNotice(ADMIN_STATE_MESSAGES.conflict.id + ' / ' + ADMIN_STATE_MESSAGES.conflict.en, 'warning')
      }
    } else {
      errorState.value = mapped
      stale.value = loaded.value
      offline.value = mapped.kind === 'OFFLINE'
    }
  } finally {
    profileSaving.value = false
  }
}

async function fetchLatestUser(): Promise<AdminUser | null> {
  try {
    const response = await $fetch.raw<{ success: boolean; data: AdminUser }>(`/api/v1/users/${userId.value}`, { retry: 0 })
    const latest = response._data?.data || null
    const latestEtag = response.headers.get('etag') || ''
    return latest && latestEtag ? latest : null
  } catch {
    return null
  }
}

async function reloadFromServer() {
  try {
    const response = await $fetch.raw<{ success: boolean; data: AdminUser }>(`/api/v1/users/${userId.value}`, { retry: 0 })
    const latest = response._data?.data
    const latestEtag = response.headers.get('etag')
    if (!latest || !latestEtag) throw new Error('incomplete')
    user.value = latest
    etag.value = latestEtag
    offline.value = false
    errorState.value = null
    stale.value = false
    conflictPending.value = false
    profileConflict.value = null
    scopeConflict.value = null
    setNotice('Data server dimuat ulang. Perubahan lokal dipertahankan; tinjau sebelum menyimpan. / Server state reloaded. Local edits are retained; review before saving.')
  } catch {
    setNotice('Data server tidak dapat dimuat. Coba lagi. / The server state could not be loaded. Try again.', 'warning')
  }
}

function rememberFacility(id: string) {
  const selected = facilitiesForPicker.value.find(item => item.id === id)
  if (selected) selectedFacilities.value = [...new Map([...selectedFacilities.value, selected].map(item => [item.id, item])).values()]
}

function toggleAssignment(id: string, checked: boolean) {
  const selected = facilitiesForPicker.value.find(item => item.id === id)
  if (checked) {
    if (!scopeForm.assignment_facility_ids.includes(id)) scopeForm.assignment_facility_ids.push(id)
    if (selected) selectedFacilities.value = [...new Map([...selectedFacilities.value, selected].map(item => [item.id, item])).values()]
  } else {
    scopeForm.assignment_facility_ids = scopeForm.assignment_facility_ids.filter(item => item !== id)
    selectedFacilities.value = selectedFacilities.value.filter(item => item.id !== id || item.id === scopeForm.facility_id)
  }
}

function toggleJurisdiction(item: { level: 'PROVINCE' | 'CITY'; province_code: string; region_id: string | null }, checked: boolean) {
  scopeForm.jurisdictions = scopeForm.jurisdictions.filter(existing => !(
    existing.level === item.level
    && (item.level === 'PROVINCE' ? existing.province_code === item.province_code : existing.region_id === item.region_id)
  ))
  if (checked) scopeForm.jurisdictions.push(item)
}

function isJurisdictionSelected(item: { level: 'PROVINCE' | 'CITY'; province_code: string; region_id: string | null }): boolean {
  return scopeForm.jurisdictions.some(existing => existing.level === item.level
    && (item.level === 'PROVINCE' ? existing.province_code === item.province_code : existing.region_id === item.region_id))
}

function resetScopeDraft() {
  if (!user.value) return
  scopeForm.reason = ''
  scopeErrors.value = {}
  scopeConflict.value = null
  applyScope(user.value)
}

async function saveAdministration() {
  if (!user.value || scopeSaving.value || !canEditAdministration.value || conflictPending.value || !referencesReady.value || scopeReferenceUnavailable.value) return
  scopeErrors.value = {}
  scopeConflict.value = null
  const reasonError = validateAdministrativeReason(scopeForm.reason)
  if (reasonError) {
    scopeErrors.value = { reason: reasonError }
    return
  }
  if (roleChanged.value && scopeForm.role_name === 'PLATFORM_ADMIN' && !isSuperAdmin.value) {
    scopeErrors.value = { role_name: 'Hanya super-admin yang dapat memberikan peran Admin Platform. / Only a super-admin can grant the Platform Admin role.' }
    return
  }
  if (!roleChanged.value && !scopeChanged.value) {
    scopeErrors.value = { reason: 'Tidak ada perubahan peran atau cakupan. / There is no role or scope change.' }
    return
  }
  if (roleChanged.value && !canAssignRole.value) {
    scopeErrors.value = { role_name: 'Anda tidak memiliki izin mengubah peran. / You do not have permission to change roles.' }
    return
  }
  if (scopeChanged.value && !canAssignScope.value) {
    scopeErrors.value = { reason: 'Anda tidak memiliki izin mengubah cakupan. / You do not have permission to change scope.' }
    return
  }

  const atomic = roleChanged.value && (scopeChanged.value || requiresAtomicRoleAndScope(user.value.role.name, scopeForm.role_name))
  scopeSaving.value = true
  try {
    const request = atomic || scopeChanged.value
      ? $fetch.raw<{ success: boolean; data: AdminUser }>(`/api/v1/users/${userId.value}/scope`, {
        method: 'PUT',
        retry: 0,
        headers: { 'If-Match': etag.value, 'x-csrf-token': csrfHeader() },
        body: {
          ...(roleChanged.value ? { role_name: scopeForm.role_name } : {}),
          facility_id: scopeShape.value === 'FACILITY' ? (scopeForm.facility_id || null) : null,
          region_id: null,
          jurisdictions: scopeShape.value === 'JURISDICTIONS' ? scopeForm.jurisdictions : [],
          assignment_facility_ids: scopeShape.value === 'ASSIGNMENTS' ? scopeForm.assignment_facility_ids : [],
          reason: scopeForm.reason.trim(),
        },
      })
      : $fetch.raw<{ success: boolean; data: AdminUser }>(`/api/v1/users/${userId.value}/role`, {
        method: 'PUT',
        retry: 0,
        headers: { 'If-Match': etag.value, 'x-csrf-token': csrfHeader() },
        body: { role_name: scopeForm.role_name, reason: scopeForm.reason.trim() },
      })
    const response = await request
    const nextEtag = response.headers.get('etag') || ''
    if (nextEtag) etag.value = nextEtag
    scopeForm.reason = ''
    setNotice(atomic || scopeChanged.value
      ? 'Peran dan cakupan diperbarui dalam satu transaksi. / Role and scope updated in one transaction.'
      : 'Peran diperbarui. / Role updated.')
    await loadUser('refresh')
  } catch (cause) {
    const mapped = mapAdminError(cause)
    if (mapped.kind === 'CONFLICT') {
      conflictPending.value = true
      setNotice(ADMIN_STATE_MESSAGES.conflict.id + ' / ' + ADMIN_STATE_MESSAGES.conflict.en, 'warning')
      const latest = await fetchLatestUser()
      if (latest) {
        scopeConflict.value = {
          server: latest,
          local: {
            role_name: scopeForm.role_name,
            facility_id: scopeForm.facility_id,
            assignment_facility_ids: [...scopeForm.assignment_facility_ids],
            jurisdictions: [...scopeForm.jurisdictions],
          },
        }
      }
    } else if (mapped.kind === 'VALIDATION' || mapped.kind === 'FORBIDDEN') {
      scopeErrors.value = { reason: mapped.message || ADMIN_STATE_MESSAGES.noAccess.id }
    } else {
      errorState.value = mapped
      stale.value = loaded.value
      offline.value = mapped.kind === 'OFFLINE'
    }
  } finally {
    scopeSaving.value = false
  }
}

function openLifecycle(action: 'deactivate' | 'reactivate') {
  lifecycleAction.value = action
  lifecycleReason.value = ''
  lifecycleError.value = ''
}

function cancelLifecycle() {
  lifecycleAction.value = null
  lifecycleReason.value = ''
  lifecycleError.value = ''
}

async function confirmLifecycle() {
  if (!lifecycleAction.value || lifecycleSaving.value || isSelf.value || conflictPending.value) return
  if (lifecycleAction.value === 'deactivate' ? !canDeactivate.value : !canUpdate.value) return
  const reasonError = validateAdministrativeReason(lifecycleReason.value)
  if (reasonError) {
    lifecycleError.value = reasonError
    return
  }
  const action = lifecycleAction.value
  lifecycleSaving.value = true
  lifecycleError.value = ''
  try {
    const response = await $fetch.raw<{ success: boolean; data: AdminUser }>(`/api/v1/users/${userId.value}/${action}`, {
      method: 'POST',
      retry: 0,
      headers: { 'If-Match': etag.value, 'x-csrf-token': csrfHeader() },
      body: { reason: lifecycleReason.value.trim() },
    })
    const nextEtag = response.headers.get('etag') || ''
    if (nextEtag) etag.value = nextEtag
    cancelLifecycle()
    setNotice(action === 'deactivate'
      ? 'Akun dinonaktifkan untuk akses aplikasi IHSS. / The account is deactivated for IHSS application access.'
      : 'Akun diaktifkan kembali. / The account is reactivated.')
    await loadUser('refresh')
  } catch (cause) {
    const mapped = mapAdminError(cause)
    lifecycleError.value = mapped.kind === 'CONFLICT'
      ? ADMIN_STATE_MESSAGES.conflict.id + ' / ' + ADMIN_STATE_MESSAGES.conflict.en
      : (mapped.message || 'Status akun tidak dapat diubah. / The account status could not be changed.')
    if (mapped.kind === 'CONFLICT') {
      conflictPending.value = true
    } else if (mapped.kind === 'OFFLINE') {
      offline.value = true
    }
  } finally {
    lifecycleSaving.value = false
  }
}

async function loadReferencePage<T>(url: string, page: number, extra: Record<string, string | number> = {}, pageSize = 100): Promise<Paginated<T>> {
  return await $fetch<Paginated<T>>(url, { query: { page, page_size: pageSize, ...extra }, retry: 0 })
}

async function loadAllReferencePages<T>(url: string): Promise<T[]> {
  const rows: T[] = []
  let page = 1
  let totalPages = 1
  do {
    const response = await loadReferencePage<T>(url, page, {}, 100)
    rows.push(...response.data)
    totalPages = response.meta.pagination.total_pages
    page += 1
  } while (page <= totalPages)
  return rows
}

async function loadFacilityPage(page = 1) {
  facilityError.value = false
  try {
    const response = await loadReferencePage<Facility>('/api/v1/facilities', page, {
      is_active: 'true',
      ...(facilitySearch.value.trim() ? { q: facilitySearch.value.trim() } : {}),
    }, 50)
    facilities.value = response.data
    facilityPage.value = response.meta.pagination.page
    facilityTotalPages.value = response.meta.pagination.total_pages
    facilityTotal.value = response.meta.pagination.total
  } catch (error) {
    facilityError.value = true
    throw error
  }
}

async function searchFacilities(page = 1) {
  try {
    await loadFacilityPage(page)
  } catch {
    facilityError.value = true
  }
}

async function loadSelectedFacilities() {
  const ids = [...new Set([
    ...(user.value?.facility_id ? [user.value.facility_id] : []),
    ...(user.value?.facility_assignments.map(item => item.facility_id) || []),
  ])]
  const rows: Facility[] = []
  for (let offset = 0; offset < ids.length; offset += 100) {
    const batch = ids.slice(offset, offset + 100)
    const response = await loadReferencePage<Facility>('/api/v1/facilities', 1, { ids: batch.join(',') }, 100)
    rows.push(...response.data)
  }
  selectedFacilities.value = rows
}

async function loadReferences() {
  if (!canRead.value) return
  facilityError.value = false
  regionError.value = false
  const [facilityResult, regionResult, selectedResult] = await Promise.allSettled([
    loadFacilityPage(1),
    loadAllReferencePages<Region>('/api/v1/regions'),
    loadSelectedFacilities(),
  ])
  if (facilityResult.status === 'rejected' || selectedResult.status === 'rejected') facilityError.value = true
  if (regionResult.status === 'fulfilled') regions.value = regionResult.value
  else regionError.value = true
  referencesReady.value = true
}

onMounted(async () => {
  if (typeof navigator !== 'undefined') offline.value = navigator.onLine === false
  if (!canRead.value) return
  await loadUser('initial')
  await loadReferences()
})
</script>

<template>
  <section class="space-y-6">
    <header class="space-y-2">
      <NuxtLink to="/admin/users" class="text-sm underline">← Kembali ke pengguna / <span lang="en">Back to users</span></NuxtLink>
      <h1 class="text-2xl font-semibold tracking-tight">Detail pengguna / <span lang="en">User details</span></h1>
      <p class="text-sm text-muted-foreground">
        Kelola profil, peran, cakupan, dan status akun. / <span lang="en">Manage the profile, role, scope, and account status.</span>
      </p>
    </header>

    <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-6">
      {{ ADMIN_STATE_MESSAGES.forbidden.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.forbidden.en }}</span>
    </p>

    <template v-else>
      <p v-if="offline" role="status" aria-live="polite" class="sticky top-0 z-10 rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
        {{ ADMIN_STATE_MESSAGES.offline.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.offline.en }}</span>
      </p>

      <p v-if="notice || conflictPending" role="status" aria-live="polite" class="rounded-lg border p-3 text-sm" :class="noticeKind === 'success' && !conflictPending ? 'border-green-300 bg-green-50 text-green-900' : 'border-amber-300 bg-amber-50 text-amber-900'">
        {{ notice || (ADMIN_STATE_MESSAGES.conflict.id + ' / ' + ADMIN_STATE_MESSAGES.conflict.en) }}
        <button v-if="conflictPending" type="button" class="ml-1 underline" @click="reloadFromServer">Muat ulang data server / <span lang="en">Reload server state</span></button>
      </p>

      <div v-if="loading" role="status" aria-busy="true" aria-live="polite" class="space-y-2 rounded-xl border bg-background p-5">
        <p class="text-sm text-muted-foreground">{{ ADMIN_STATE_MESSAGES.loading.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.loading.en }}</span></p>
        <div v-for="row in 4" :key="row" class="h-8 animate-pulse rounded bg-muted" />
      </div>

      <div v-else-if="errorState && errorState.kind === 'FORBIDDEN'" role="alert" class="rounded-xl border bg-background p-6">
        <p class="font-medium">{{ ADMIN_STATE_MESSAGES.forbidden.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.forbidden.en }}</span></p>
        <NuxtLink to="/dashboard" class="mt-2 inline-block text-sm underline">Kembali ke dashboard / <span lang="en">Back to dashboard</span></NuxtLink>
      </div>

      <div v-else-if="notFound" role="status" class="rounded-xl border bg-background p-6">
        <p class="font-medium">Pengguna tidak ditemukan. / <span lang="en">User not found.</span></p>
        <NuxtLink to="/admin/users" class="mt-2 inline-block text-sm underline">Kembali ke direktori / <span lang="en">Back to directory</span></NuxtLink>
      </div>

      <div v-else-if="errorState" role="alert" class="space-y-2 rounded-xl border bg-background p-6">
        <p class="text-sm text-red-700">{{ ADMIN_STATE_MESSAGES.error.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.error.en }}</span></p>
        <p v-if="errorState.message" class="text-sm text-muted-foreground">{{ errorState.message }}</p>
        <p v-if="errorState.requestId" class="text-xs text-muted-foreground">ID permintaan / <span lang="en">Request ID</span>: {{ errorState.requestId }}</p>
        <button type="button" class="rounded-md border px-3 py-2 text-sm" @click="loadUser('refresh')">Coba lagi / <span lang="en">Retry</span></button>
      </div>

      <template v-else-if="user">
        <p v-if="stale" role="status" aria-live="polite" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
          {{ ADMIN_STATE_MESSAGES.stale.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.stale.en }}</span>
        </p>
        <p v-if="refreshing" role="status" aria-live="polite" class="text-sm text-muted-foreground">
          {{ ADMIN_STATE_MESSAGES.refreshing.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.refreshing.en }}</span>
        </p>

        <div class="flex flex-wrap items-center gap-3">
          <button type="button" class="rounded-md border bg-background px-3 py-2 text-sm disabled:opacity-50" :disabled="refreshing || offline" @click="loadUser('refresh')">
            Muat ulang / <span lang="en">Refresh</span>
          </button>
          <button type="button" class="rounded-md border bg-background px-3 py-2 text-sm" @click="reloadFromServer">
            Muat ulang data server / <span lang="en">Reload server state</span>
          </button>
        </div>

        <section class="rounded-xl border bg-background p-6" aria-labelledby="profile-heading">
          <h2 id="profile-heading" class="text-lg font-semibold">Profil pengguna / <span lang="en">User profile</span></h2>
          <dl class="mt-4 grid gap-4 sm:grid-cols-2">
            <div><dt class="text-xs text-muted-foreground">Username</dt><dd class="font-medium break-all">{{ user.username }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Email</dt><dd class="font-medium break-all">{{ user.email }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Peran / <span lang="en">Role</span></dt><dd class="font-medium">{{ roleLabel }}</dd></div>
            <div>
              <dt class="text-xs text-muted-foreground">Status</dt>
              <dd class="font-medium">
                <span class="inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium" :class="user.is_active ? 'bg-green-100 text-green-800' : 'bg-red-100 text-red-800'">
                  {{ user.is_active ? 'Aktif / Active' : 'Nonaktif / Inactive' }}
                </span>
                <span v-if="user.is_super_admin" class="ml-2 rounded bg-slate-200 px-2 py-0.5 text-xs">Super-admin</span>
              </dd>
            </div>
            <div><dt class="text-xs text-muted-foreground">Cakupan peran / <span lang="en">Role scope</span></dt><dd class="font-medium break-all">{{ typeSummary }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Wilayah / <span lang="en">Jurisdictions</span></dt><dd class="font-medium break-all">{{ jurisdictionSummary }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Penugasan fasilitas / <span lang="en">Facility assignments</span></dt><dd class="font-medium break-all">{{ assignmentSummary }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Dibuat / <span lang="en">Created</span></dt><dd class="font-medium">{{ formatDateTime(user.created_at, 'id') }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Diperbarui / <span lang="en">Updated</span></dt><dd class="font-medium">{{ formatDateTime(user.updated_at, 'id') }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Login terakhir / <span lang="en">Last login</span></dt><dd class="font-medium">{{ formatDateTime(user.last_login_at, 'id') }}</dd></div>
            <div><dt class="text-xs text-muted-foreground">Login pertama / <span lang="en">First login</span></dt><dd class="font-medium">{{ user.is_first_login ? 'Belum selesai / Pending' : 'Selesai / Completed' }}</dd></div>
          </dl>

          <form v-if="canEditProfile" class="mt-6 space-y-4 border-t pt-5" novalidate @submit.prevent="saveProfile">
            <h3 class="font-medium">Perbarui profil / <span lang="en">Update profile</span></h3>
            <p class="text-sm text-muted-foreground">
              Hanya nama lengkap dan telepon yang dapat diubah. Email terverifikasi dan identitas Auth dikelola terpisah. /
              <span lang="en">Only the full name and phone are editable. The verified email and Auth identity are managed separately.</span>
            </p>
            <div class="grid gap-4 sm:grid-cols-2">
              <div class="space-y-1">
                <label for="profile-full-name" class="text-sm font-medium">Nama lengkap / <span lang="en">Full name</span></label>
                <input id="profile-full-name" v-model="profileForm.full_name" :aria-invalid="!!profileErrors.full_name" :aria-describedby="profileErrors.full_name ? 'profile-full-name-error' : undefined" maxlength="200" required class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
                <p v-if="profileErrors.full_name" id="profile-full-name-error" class="text-sm text-red-700">{{ profileErrors.full_name }}</p>
              </div>
              <div class="space-y-1">
                <label for="profile-phone" class="text-sm font-medium">Telepon / <span lang="en">Phone</span></label>
                <input id="profile-phone" v-model="profileForm.phone" :aria-invalid="!!profileErrors.phone" :aria-describedby="profileErrors.phone ? 'profile-phone-error' : undefined" maxlength="20" inputmode="tel" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
                <p v-if="profileErrors.phone" id="profile-phone-error" class="text-sm text-red-700">{{ profileErrors.phone }}</p>
              </div>
            </div>
            <div v-if="profileConflict" role="alert" class="space-y-2 rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
              <p>{{ ADMIN_STATE_MESSAGES.conflict.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.conflict.en }}</span></p>
              <dl class="grid gap-2 sm:grid-cols-2">
                <div><dt class="text-xs">Server: nama / <span lang="en">name</span></dt><dd>{{ profileConflict.server.full_name }}</dd></div>
                <div><dt class="text-xs">Server: telepon / <span lang="en">phone</span></dt><dd>{{ profileConflict.server.phone || '—' }}</dd></div>
                <div><dt class="text-xs">Lokal / <span lang="en">Local</span>: nama</dt><dd>{{ profileConflict.local.full_name }}</dd></div>
                <div><dt class="text-xs">Lokal / <span lang="en">Local</span>: telepon</dt><dd>{{ profileConflict.local.phone || '—' }}</dd></div>
              </dl>
              <div class="flex flex-wrap gap-2">
                <button type="button" class="rounded-md border px-3 py-2" @click="reloadFromServer">Muat ulang / <span lang="en">Reload</span></button>
              </div>
            </div>
            <button type="submit" :disabled="profileSaving || offline || conflictPending" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground disabled:opacity-50">
              {{ profileSaving ? 'Menyimpan… / Saving…' : 'Simpan profil / Save profile' }}
            </button>
          </form>

          <p v-if="!canUpdate" class="mt-4 rounded-lg bg-muted/50 p-3 text-sm">
            Anda tidak memiliki izin mengubah profil pengguna lain. / <span lang="en">You do not have permission to edit another user's profile.</span>
          </p>
        </section>

        <section class="rounded-xl border bg-background p-6" aria-labelledby="access-heading">
          <h2 id="access-heading" class="text-lg font-semibold">Peran dan cakupan / <span lang="en">Role and scope</span></h2>
          <p class="mt-1 text-sm text-muted-foreground">
            Setiap perubahan wajib memiliki alasan administratif 8–500 karakter dan menggunakan versi data terbaru (ETag). /
            <span lang="en">Every change requires an administrative reason of 8–500 characters and the latest data version (ETag).</span>
          </p>
          <p v-if="administrationDisabledReason" role="status" class="mt-3 rounded-lg bg-muted/50 p-3 text-sm">{{ administrationDisabledReason }}</p>

          <form v-if="canEditAdministration && !scopeReferenceUnavailable" class="mt-4 space-y-4" novalidate @submit.prevent="saveAdministration">
            <div class="space-y-1">
              <label for="admin-role" class="text-sm font-medium">Peran / <span lang="en">Role</span></label>
              <select id="admin-role" v-model="scopeForm.role_name" :aria-invalid="!!scopeErrors.role_name" :aria-describedby="scopeErrors.role_name ? 'admin-role-error' : undefined" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
                <option v-for="option in ROLE_OPTIONS" :key="option.value" :value="option.value" :disabled="option.value === 'PLATFORM_ADMIN' && !isSuperAdmin">
                  {{ option.label.id }} / {{ option.label.en }}
                </option>
              </select>
              <p v-if="scopeErrors.role_name" id="admin-role-error" class="text-sm text-red-700">{{ scopeErrors.role_name }}</p>
              <p v-if="roleChanged" class="text-xs text-amber-800">
                Cakupan saat ini tidak sesuai dengan peran baru dan akan diganti dalam satu transaksi. /
                <span lang="en">The current scope does not fit the new role and will be replaced in one transaction.</span>
              </p>
            </div>

            <div v-if="scopeShape === 'FACILITY' || scopeShape === 'ASSIGNMENTS'" class="space-y-2 rounded-lg border bg-muted/20 p-3">
              <label for="facility-search" class="text-sm font-medium">Cari fasilitas / <span lang="en">Search facilities</span></label>
              <div class="flex flex-wrap gap-2">
                <input id="facility-search" v-model="facilitySearch" type="search" maxlength="100" class="min-w-0 flex-1 rounded-md border bg-background px-3 py-2 text-sm" @keydown.enter.prevent="searchFacilities(1)" />
                <button id="detail-facility-search-button" type="button" class="rounded-md border px-3 py-2 text-sm" :disabled="scopeSaving" @click="searchFacilities(1)">Cari / <span lang="en">Search</span></button>
              </div>
              <p class="text-xs text-muted-foreground">{{ facilityTotal }} fasilitas / <span lang="en">facilities</span> · {{ facilityTotalPages ? facilityPage : 0 }} / {{ facilityTotalPages }}</p>
              <div class="flex gap-2">
                <button id="detail-facility-previous" type="button" class="rounded-md border px-3 py-1.5 text-sm disabled:opacity-50" :disabled="facilityPage <= 1" @click="searchFacilities(facilityPage - 1)">Sebelumnya / <span lang="en">Previous</span></button>
                <button id="detail-facility-next" type="button" class="rounded-md border px-3 py-1.5 text-sm disabled:opacity-50" :disabled="facilityPage >= facilityTotalPages" @click="searchFacilities(facilityPage + 1)">Berikutnya / <span lang="en">Next</span></button>
              </div>
              <div v-if="scopeShape === 'FACILITY'" class="space-y-1">
                <label for="admin-facility" class="text-sm font-medium">Fasilitas / <span lang="en">Facility</span></label>
                <select id="admin-facility" v-model="scopeForm.facility_id" @change="rememberFacility(scopeForm.facility_id)" class="w-full rounded-md border bg-background px-3 py-2 text-sm">
                  <option value="">Pilih fasilitas / <span lang="en">Select facility</span></option>
                  <option v-for="facility in facilitiesForPicker" :key="facility.id" :value="facility.id">{{ facility.name }}<template v-if="!facility.is_active"> (Nonaktif / Inactive)</template></option>
                </select>
              </div>
              <fieldset v-if="scopeShape === 'ASSIGNMENTS'" class="space-y-2">
                <legend class="text-sm font-medium">Penugasan fasilitas / <span lang="en">Facility assignments</span></legend>
                <div class="max-h-64 space-y-1 overflow-auto rounded-md border p-3">
                  <p v-if="!facilitiesForPicker.length" class="text-sm text-muted-foreground">Tidak ada fasilitas aktif yang cocok. / <span lang="en">No active facilities match.</span></p>
                  <label v-for="facility in facilitiesForPicker" :key="facility.id" class="flex items-center gap-2 text-sm">
                    <input type="checkbox" :value="facility.id" :checked="scopeForm.assignment_facility_ids.includes(facility.id)" :disabled="!facility.is_active" @change="toggleAssignment(facility.id, ($event.target as HTMLInputElement).checked)" />
                    {{ facility.name }} ({{ facility.facility_code }})<span v-if="!facility.is_active"> · Nonaktif / Inactive</span>
                  </label>
                </div>
              </fieldset>
            </div>

            <fieldset v-if="scopeShape === 'JURISDICTIONS'" class="space-y-2">
              <legend class="text-sm font-medium">Wilayah / <span lang="en">Jurisdictions</span></legend>
              <div class="max-h-72 space-y-1 overflow-auto rounded-md border p-3">
                <label v-for="[code, name] in provinces" :key="code" class="flex items-center gap-2 text-sm">
                  <input type="checkbox" :checked="isJurisdictionSelected({ level: 'PROVINCE', province_code: code, region_id: null })" @change="toggleJurisdiction({ level: 'PROVINCE', province_code: code, region_id: null }, ($event.target as HTMLInputElement).checked)" />
                  {{ name }} ({{ code }}) · Provinsi
                </label>
                <label v-for="region in regions" :key="region.id" class="flex items-center gap-2 text-sm">
                  <input type="checkbox" :checked="isJurisdictionSelected({ level: 'CITY', province_code: region.province_code, region_id: region.id })" @change="toggleJurisdiction({ level: 'CITY', province_code: region.province_code, region_id: region.id }, ($event.target as HTMLInputElement).checked)" />
                  {{ [region.city_name, region.district_name].filter(Boolean).join(', ') }}, {{ region.province_name }}
                </label>
              </div>
            </fieldset>

            <p v-if="scopeShape === 'NATIONAL'" class="rounded-lg bg-muted/50 p-3 text-sm">
              Cakupan nasional; tidak ada fasilitas atau wilayah. / <span lang="en">National scope; no facility or jurisdiction.</span>
            </p>

            <div class="space-y-1">
              <label for="admin-reason" class="text-sm font-medium">Alasan administratif / <span lang="en">Administrative reason</span></label>
              <textarea id="admin-reason" v-model="scopeForm.reason" rows="3" maxlength="500" :aria-invalid="!!scopeErrors.reason" :aria-describedby="scopeErrors.reason ? 'admin-reason-error' : 'admin-reason-hint'" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
              <p id="admin-reason-hint" class="text-xs text-muted-foreground">{{ scopeForm.reason.length }} / 500 · 8–500 karakter / characters</p>
              <p v-if="scopeErrors.reason" id="admin-reason-error" class="text-sm text-red-700">{{ scopeErrors.reason }}</p>
            </div>

            <div v-if="scopeConflict" role="alert" class="space-y-2 rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
              <p>{{ ADMIN_STATE_MESSAGES.conflict.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.conflict.en }}</span></p>
              <p>Server: {{ ROLE_LABELS[scopeConflict.server.role.name as keyof typeof ROLE_LABELS]?.id || scopeConflict.server.role.display_name }} · {{ formatDateTime(scopeConflict.server.updated_at, 'id') }}</p>
              <p>Lokal / <span lang="en">Local</span>: {{ ROLE_LABELS[(scopeConflict.local as any).role_name as keyof typeof ROLE_LABELS]?.id || (scopeConflict.local as any).role_name }}</p>
              <div class="flex flex-wrap gap-2">
                <button type="button" class="rounded-md border px-3 py-2" @click="reloadFromServer">Muat ulang data server / <span lang="en">Reload server state</span></button>
              </div>
            </div>

            <div class="flex flex-wrap gap-2">
              <button type="submit" :disabled="scopeSaving || offline || conflictPending || !referencesReady" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground disabled:opacity-50">
                {{ scopeSaving ? 'Menyimpan… / Saving…' : 'Simpan peran dan cakupan / Save role and scope' }}
              </button>
              <button type="button" :disabled="scopeSaving" class="rounded-md border px-3 py-2 text-sm" @click="resetScopeDraft">
                Batalkan perubahan / <span lang="en">Discard changes</span>
              </button>
            </div>
            <p v-if="roleChanged && !requiresAtomicRoleAndScope(user.role.name, scopeForm.role_name) && !scopeChanged" class="text-xs text-muted-foreground">
              Perubahan peran saja akan dikirim ke endpoint peran. / <span lang="en">A role-only change uses the role endpoint.</span>
            </p>
          </form>

          <p v-else-if="scopeReferenceUnavailable" class="mt-3 rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900">
            {{ ADMIN_STATE_MESSAGES.referenceUnavailable.id }} / <span lang="en">{{ ADMIN_STATE_MESSAGES.referenceUnavailable.en }}</span>
            <button type="button" class="ml-1 underline" @click="loadReferences">Coba lagi / <span lang="en">Retry</span></button>
          </p>
          <p v-else-if="isSelf" class="mt-3 text-sm text-muted-foreground">
            Anda tidak dapat mengubah peran atau cakupan akun sendiri. / <span lang="en">You cannot change your own role or scope.</span>
          </p>
        </section>

        <section class="rounded-xl border bg-background p-6" aria-labelledby="lifecycle-heading">
          <h2 id="lifecycle-heading" class="text-lg font-semibold">Status akun / <span lang="en">Account status</span></h2>
          <p class="mt-1 text-sm text-muted-foreground">
            Menonaktifkan profil menghentikan akses aplikasi IHSS pada permintaan berikutnya. Tindakan ini tidak mencabut atau menghapus sesi/JWT Supabase Auth. /
            <span lang="en">Deactivating the profile stops IHSS application access on the next request. It does not revoke or delete the Supabase Auth session/JWT.</span>
          </p>

          <p v-if="isSelf" role="status" class="mt-3 rounded-lg bg-muted/50 p-3 text-sm">
            Anda tidak dapat menonaktifkan akun sendiri. / <span lang="en">You cannot deactivate your own account.</span>
          </p>

          <div v-else class="mt-4 space-y-3">
            <button v-if="canDeactivate && user.is_active" type="button" class="rounded-md bg-red-600 px-4 py-2 text-sm font-medium text-white disabled:opacity-50" :disabled="offline" @click="openLifecycle('deactivate')">
              Nonaktifkan akun / <span lang="en">Deactivate account</span>
            </button>
            <button v-if="canUpdate && !user.is_active" type="button" class="rounded-md bg-green-700 px-4 py-2 text-sm font-medium text-white disabled:opacity-50" :disabled="offline" @click="openLifecycle('reactivate')">
              Aktifkan kembali / <span lang="en">Reactivate account</span>
            </button>

            <div v-if="lifecycleAction" role="alertdialog" aria-modal="true" :aria-labelledby="`lifecycle-title-${lifecycleAction}`" class="space-y-3 rounded-lg border border-red-300 bg-red-50 p-4">
              <h3 :id="`lifecycle-title-${lifecycleAction}`" class="font-medium">
                {{ lifecycleAction === 'deactivate' ? 'Konfirmasi penonaktifan / Confirm deactivation' : 'Konfirmasi pengaktifan / Confirm reactivation' }}
              </h3>
              <p class="text-sm">
                {{ lifecycleAction === 'deactivate'
                  ? 'Pengguna tidak akan dapat mengakses aplikasi IHSS setelah tindakan ini. / The user will not be able to access the IHSS application after this action.'
                  : 'Pengguna dapat mengakses aplikasi IHSS lagi pada permintaan berikutnya. / The user can access the IHSS application again on the next request.' }}
              </p>
              <div class="space-y-1">
                <label for="lifecycle-reason" class="text-sm font-medium">Alasan administratif / <span lang="en">Administrative reason</span></label>
                <textarea id="lifecycle-reason" v-model="lifecycleReason" rows="2" maxlength="500" :aria-invalid="!!lifecycleError" :aria-describedby="lifecycleError ? 'lifecycle-error' : undefined" class="w-full rounded-md border bg-white px-3 py-2 text-sm" />
                <p v-if="lifecycleError" id="lifecycle-error" class="text-sm text-red-700">{{ lifecycleError }}</p>
              </div>
              <div class="flex flex-wrap gap-2">
                <button type="button" class="rounded-md bg-red-700 px-4 py-2 text-sm text-white disabled:opacity-50" :disabled="lifecycleSaving" @click="confirmLifecycle">
                  {{ lifecycleSaving ? 'Memproses… / Processing…' : (lifecycleAction === 'deactivate' ? 'Ya, nonaktifkan / Yes, deactivate' : 'Ya, aktifkan / Yes, reactivate') }}
                </button>
                <button type="button" class="rounded-md border bg-white px-3 py-2 text-sm" :disabled="lifecycleSaving" @click="cancelLifecycle">
                  Batal / <span lang="en">Cancel</span>
                </button>
              </div>
            </div>

            <NuxtLink to="/admin/users/reconciliations" class="block text-sm underline">
              Lihat rekonsiliasi provisioning / <span lang="en">View provisioning reconciliation</span>
            </NuxtLink>
          </div>
        </section>
      </template>
    </template>
  </section>
</template>
