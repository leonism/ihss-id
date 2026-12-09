// Shared, framework-free logic for the Phase 4A user administration console.
// Pages import these helpers through Nuxt auto-imports; tests import them directly.

export const USER_ROLE_NAMES = [
  'FACILITY_ADMIN',
  'FIELD_ENGINEER',
  'DINAS_KESEHATAN',
  'PLATFORM_ADMIN',
  'KEMENKES',
] as const

export type AdminRoleName = typeof USER_ROLE_NAMES[number]

export type BilingualCopy = { id: string; en: string }

export const ROLE_LABELS: Record<AdminRoleName, BilingualCopy> = {
  FACILITY_ADMIN: { id: 'Admin Fasilitas', en: 'Facility Admin' },
  FIELD_ENGINEER: { id: 'Engineer Lapangan', en: 'Field Engineer' },
  DINAS_KESEHATAN: { id: 'Dinas Kesehatan', en: 'Dinas Kesehatan' },
  PLATFORM_ADMIN: { id: 'Admin Platform', en: 'Platform Admin' },
  KEMENKES: { id: 'Kemenkes', en: 'Kemenkes' },
}

export const ROLE_OPTIONS = USER_ROLE_NAMES.map(value => ({ value, label: ROLE_LABELS[value] }))

export type ScopeShape = 'FACILITY' | 'ASSIGNMENTS' | 'JURISDICTIONS' | 'NATIONAL'

export function scopeShapeForRole(role: string): ScopeShape {
  if (role === 'FACILITY_ADMIN') return 'FACILITY'
  if (role === 'FIELD_ENGINEER') return 'ASSIGNMENTS'
  if (role === 'DINAS_KESEHATAN') return 'JURISDICTIONS'
  return 'NATIONAL'
}

/** True when changing role requires a different scope shape. */
export function requiresAtomicRoleAndScope(previousRole: string, nextRole: string): boolean {
  return scopeShapeForRole(previousRole) !== scopeShapeForRole(nextRole)
}

export const USER_PAGE_SIZES = [25, 50, 100] as const
export const USER_SORT_OPTIONS = [
  { value: '-created_at', label: { id: 'Terbaru dibuat', en: 'Newest created' } },
  { value: 'created_at', label: { id: 'Terlama dibuat', en: 'Oldest created' } },
  { value: 'full_name', label: { id: 'Nama A–Z', en: 'Name A–Z' } },
  { value: '-full_name', label: { id: 'Nama Z–A', en: 'Name Z–A' } },
] as const

export type AdminUserSort = typeof USER_SORT_OPTIONS[number]['value']

export type UserDirectoryFilters = {
  q: string
  role: string
  facilityId: string
  regionId: string
  isActive: '' | 'true' | 'false'
  sort: string
  page: number
  pageSize: number
}

export function hasActiveDirectoryFilters(filters: Pick<UserDirectoryFilters, 'q' | 'role' | 'facilityId' | 'regionId' | 'isActive'>): boolean {
  return Boolean(filters.q.trim() || filters.role || filters.facilityId || filters.regionId || filters.isActive)
}

/**
 * Builds the strict GET /users query. Empty filters are omitted, page size is
 * clamped to the API maximum of 100 and pages never fall below 1.
 */
export function buildUserListQuery(filters: UserDirectoryFilters): Record<string, string | number> {
  const query: Record<string, string | number> = {
    page: Math.max(1, Math.trunc(filters.page) || 1),
    page_size: Math.min(100, Math.max(1, Math.trunc(filters.pageSize) || 25)),
  }
  const term = filters.q.trim()
  if (term) query.q = term
  if (filters.role) query.role = filters.role
  if (filters.facilityId) query.facility_id = filters.facilityId
  if (filters.regionId) query.region_id = filters.regionId
  if (filters.isActive) query.is_active = filters.isActive
  const sort = USER_SORT_OPTIONS.some(option => option.value === filters.sort) ? filters.sort : '-created_at'
  query.sort = sort
  return query
}

export type DirectoryEmptyState = 'none' | 'no-data' | 'no-results'

export function directoryEmptyState(loaded: boolean, total: number, hasFilters: boolean): DirectoryEmptyState {
  if (!loaded || total > 0) return 'none'
  return hasFilters ? 'no-results' : 'no-data'
}

export type InviteFormInput = {
  username: string
  full_name: string
  email: string
  phone: string
  role_name: string
  facility_id: string
  assignment_facility_ids: string[]
  jurisdictions: {
    level: 'PROVINCE' | 'CITY'
    province_code: string
    region_id: string | null
  }[]
}

export type InvitePayload = {
  username: string
  full_name: string
  email: string
  phone: string | null
  role_name: AdminRoleName
  facility_id: string | null
  region_id: null
  jurisdictions: InviteFormInput['jurisdictions']
  assignment_facility_ids: string[]
}

const USERNAME_PATTERN = /^[A-Z0-9][A-Z0-9._-]{2,99}$/
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const PHONE_PATTERN = /^[+0-9().\s-]{6,20}$/

export function validateInviteForm(
  input: InviteFormInput,
  options: { isSuperAdmin: boolean },
): { errors: Record<string, string>; payload: InvitePayload | null } {
  const errors: Record<string, string> = {}
  const username = input.username.trim().toUpperCase()
  if (!USERNAME_PATTERN.test(username)) {
    errors.username = 'Username harus 3–100 huruf, angka, titik, garis bawah, atau tanda hubung. / Username must contain 3–100 letters, numbers, dots, underscores or hyphens.'
  }

  const fullName = input.full_name.trim()
  if (!fullName || fullName.length > 200) {
    errors.full_name = 'Nama wajib diisi (maksimum 200 karakter). / Name is required (maximum 200 characters).'
  }

  const email = input.email.trim().toLowerCase()
  if (email.length > 200 || !EMAIL_PATTERN.test(email)) {
    errors.email = 'Masukkan email yang valid (maksimum 200 karakter). / Enter a valid email (maximum 200 characters).'
  }

  const phone = input.phone.trim()
  if (phone && !PHONE_PATTERN.test(phone)) {
    errors.phone = 'Masukkan nomor telepon yang valid (6–20 karakter). / Enter a valid phone number (6–20 characters).'
  }

  const role = input.role_name as AdminRoleName
  if (!USER_ROLE_NAMES.includes(role)) {
    errors.role_name = 'Pilih peran. / Select a role.'
    return { errors, payload: null }
  }
  if (role === 'PLATFORM_ADMIN' && !options.isSuperAdmin) {
    errors.role_name = 'Hanya super-admin yang dapat membuat Admin Platform. / Only a super-admin can create a Platform Admin.'
    return { errors, payload: null }
  }

  const shape = scopeShapeForRole(role)
  if (shape === 'FACILITY' && !input.facility_id) {
    errors.facility_id = 'Pilih fasilitas. / Select a facility.'
  }
  if (shape === 'JURISDICTIONS' && input.jurisdictions.length === 0) {
    errors.jurisdictions = 'Pilih setidaknya satu wilayah. / Select at least one jurisdiction.'
  }
  if (input.jurisdictions.length > 500 || input.assignment_facility_ids.length > 500) {
    errors.scope = 'Maksimum 500 pilihan cakupan. / Maximum 500 scope selections.'
  }

  if (Object.keys(errors).length > 0) return { errors, payload: null }

  return {
    errors,
    payload: {
      username,
      full_name: fullName,
      email,
      phone: phone || null,
      role_name: role,
      facility_id: shape === 'FACILITY' ? input.facility_id : null,
      region_id: null,
      jurisdictions: shape === 'JURISDICTIONS' ? input.jurisdictions : [],
      assignment_facility_ids: shape === 'ASSIGNMENTS' ? input.assignment_facility_ids : [],
    },
  }
}

export function validateProfileUpdate(input: { full_name: string; phone: string }): Record<string, string> {
  const errors: Record<string, string> = {}
  const fullName = input.full_name.trim()
  if (!fullName || fullName.length > 200) {
    errors.full_name = 'Nama wajib diisi (maksimum 200 karakter). / Name is required (maximum 200 characters).'
  }
  const phone = input.phone.trim()
  if (phone && !PHONE_PATTERN.test(phone)) {
    errors.phone = 'Masukkan nomor telepon yang valid (6–20 karakter). / Enter a valid phone number (6–20 characters).'
  }
  return errors
}

/** Backend contract: 8–500 characters after trimming. */
export function validateAdministrativeReason(reason: string): string | null {
  const trimmed = reason.trim()
  if (trimmed.length < 8 || trimmed.length > 500) {
    return 'Alasan wajib diisi 8–500 karakter. / Reason must contain 8–500 characters.'
  }
  return null
}

/**
 * Keeps one Idempotency-Key for a logical request and only rotates it when the
 * payload changes. A retry after a timeout therefore reuses the same key.
 */
export function createIdempotencyTracker(generate: () => string = () => crypto.randomUUID()) {
  let key: string | null = null
  let fingerprint: string | null = null
  return {
    keyFor(payload: unknown): string {
      const nextFingerprint = JSON.stringify(payload)
      if (!key || fingerprint !== nextFingerprint) {
        key = generate()
        fingerprint = nextFingerprint
      }
      return key
    },
    get current(): string | null {
      return key
    },
    reset(): void {
      key = null
      fingerprint = null
    },
  }
}

export type AdminErrorKind =
  | 'FORBIDDEN'
  | 'CONFLICT'
  | 'OFFLINE'
  | 'IN_PROGRESS'
  | 'RECONCILIATION_REQUIRED'
  | 'DUPLICATE'
  | 'VALIDATION'
  | 'UNAVAILABLE'
  | 'ERROR'

export type AdminErrorState = {
  kind: AdminErrorKind
  status: number | null
  code: string
  message: string
  requestId: string | null
  retryAfterSeconds: number | null
}

/**
 * Normalises API/network errors. A missing HTTP status means the request never
 * reached the server, so the caller must preserve the idempotency key.
 */
export function mapAdminError(error: unknown): AdminErrorState {
  const candidate = (error || {}) as {
    statusCode?: number
    status?: number
    data?: { error?: { code?: string; message?: string }; meta?: { request_id?: string } }
    response?: { headers?: { get?: (name: string) => string | null } }
    retryAfter?: number
  }
  const status = candidate.statusCode ?? candidate.status ?? null
  const code = candidate.data?.error?.code || ''
  const message = candidate.data?.error?.message || ''
  const requestId = candidate.data?.meta?.request_id || null
  const retryAfterHeader = candidate.response?.headers?.get?.('retry-after')
  const retryAfterSeconds = candidate.retryAfter
    ?? (retryAfterHeader && /^\d+$/.test(retryAfterHeader) ? Number(retryAfterHeader) : null)

  if (status === null) return { kind: 'OFFLINE', status, code, message, requestId, retryAfterSeconds }
  if (status === 403) return { kind: 'FORBIDDEN', status, code, message, requestId, retryAfterSeconds }
  if (status === 409) {
    if (code === 'IN_PROGRESS') return { kind: 'IN_PROGRESS', status, code, message, requestId, retryAfterSeconds }
    if (code === 'RECONCILIATION_REQUIRED') return { kind: 'RECONCILIATION_REQUIRED', status, code, message, requestId, retryAfterSeconds }
    if (code === 'DUPLICATE_RECORD') return { kind: 'DUPLICATE', status, code, message, requestId, retryAfterSeconds }
    return { kind: 'CONFLICT', status, code, message, requestId, retryAfterSeconds }
  }
  if (status === 400 || status === 422) return { kind: 'VALIDATION', status, code, message, requestId, retryAfterSeconds }
  if (status >= 500) return { kind: 'UNAVAILABLE', status, code, message, requestId, retryAfterSeconds }
  return { kind: 'ERROR', status, code, message, requestId, retryAfterSeconds }
}

export type AdminStateMessages = {
  loading: BilingualCopy
  refreshing: BilingualCopy
  emptyNoData: BilingualCopy
  emptyNoResults: BilingualCopy
  error: BilingualCopy
  forbidden: BilingualCopy
  offline: BilingualCopy
  stale: BilingualCopy
  queued: BilingualCopy
  conflict: BilingualCopy
  referenceUnavailable: BilingualCopy
  noAccess: BilingualCopy
}

/** Copy for the ten mandatory UXDS data states, in Indonesian and English. */
export const ADMIN_STATE_MESSAGES: AdminStateMessages = {
  loading: { id: 'Memuat data…', en: 'Loading data…' },
  refreshing: { id: 'Menyegarkan data…', en: 'Refreshing data…' },
  emptyNoData: { id: 'Belum ada data pengguna.', en: 'No user records exist yet.' },
  emptyNoResults: { id: 'Tidak ada pengguna yang cocok dengan filter.', en: 'No users match the current filters.' },
  error: { id: 'Data tidak dapat dimuat.', en: 'The data could not be loaded.' },
  forbidden: { id: 'Anda tidak memiliki akses ke halaman ini.', en: 'You do not have access to this page.' },
  offline: { id: 'Anda sedang offline. Tindakan yang memerlukan server dinonaktifkan.', en: 'You are offline. Server actions are disabled.' },
  stale: { id: 'Data mungkin sudah usang. Segarkan untuk memuat data terbaru.', en: 'This data may be stale. Refresh to load the latest data.' },
  queued: { id: 'Permintaan sedang dikirim. Jangan kirim ulang.', en: 'The request is submitting. Do not submit again.' },
  conflict: { id: 'Data di server telah berubah. Muat ulang sebelum menerapkan perubahan.', en: 'The server data has changed. Reload before applying changes.' },
  referenceUnavailable: { id: 'Data referensi belum tersedia, sehingga pilihan cakupan dinonaktifkan.', en: 'Reference data is unavailable, so scope choices are disabled.' },
  noAccess: { id: 'Anda tidak memiliki izin untuk melihat atau mengubah data ini.', en: 'You do not have permission to view or change this data.' },
}

export function formatDateTime(value: string | null | undefined, locale: 'id' | 'en'): string {
  if (!value) return '—'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return '—'
  return date.toLocaleString(locale === 'id' ? 'id-ID' : 'en-GB', {
    dateStyle: 'medium',
    timeStyle: 'short',
  })
}
