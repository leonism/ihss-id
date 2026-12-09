import type { H3Event } from 'h3'
import { fail, ok } from './auth-contract'
import type { AppIdentity } from './identity'
import { createSupabaseServerClient } from './supabase'

export type EditableUserProfile = {
  full_name?: string
  phone?: string | null
}

export class ProfileUpdateValidationError extends Error {
  constructor(readonly field: string, message: string) {
    super(message)
    this.name = 'ProfileUpdateValidationError'
  }
}

export function parseEditableUserProfile(value: unknown): EditableUserProfile {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new ProfileUpdateValidationError('body', 'must be an object')
  }

  const body = value as Record<string, unknown>
  const allowed = new Set(['full_name', 'phone'])
  for (const key of Object.keys(body)) {
    if (!allowed.has(key)) {
      throw new ProfileUpdateValidationError(key, 'is not an editable profile field')
    }
  }

  const result: EditableUserProfile = {}
  if (Object.prototype.hasOwnProperty.call(body, 'full_name')) {
    if (typeof body.full_name !== 'string') {
      throw new ProfileUpdateValidationError('full_name', 'must be a string')
    }
    const fullName = body.full_name.trim()
    if (!fullName || fullName.length > 200) {
      throw new ProfileUpdateValidationError('full_name', 'must contain 1-200 characters')
    }
    result.full_name = fullName
  }

  if (Object.prototype.hasOwnProperty.call(body, 'phone')) {
    if (body.phone !== null && typeof body.phone !== 'string') {
      throw new ProfileUpdateValidationError('phone', 'must be a string or null')
    }
    const phone = typeof body.phone === 'string' ? (body.phone.trim() || null) : null
    if (phone !== null && (phone.length > 20 || !/^[+0-9().\s-]{6,20}$/.test(phone))) {
      throw new ProfileUpdateValidationError('phone', 'must be a valid phone number of at most 20 characters')
    }
    result.phone = phone
  }

  if (Object.keys(result).length === 0) {
    throw new ProfileUpdateValidationError('body', 'must include full_name or phone')
  }
  return result
}

/** Strong entity tag for optimistic profile updates. */
export function profileEtag(updatedAt: string): string {
  return `"${updatedAt}"`
}

type ProfileRow = {
  id: string
  username: string
  full_name: string
  email: string
  phone: string | null
  role_id: string
  facility_id: string | null
  region_id: string | null
  is_active: boolean
  is_first_login: boolean
  is_super_admin: boolean
  last_login_at: string | null
  created_at: string
  updated_at: string
  roles?: { role_name?: string; display_name?: string } | null
}

export async function updateUserProfile(
  event: H3Event,
  identity: AppIdentity,
  targetUserId: string,
  rawBody: unknown,
) {
  if (targetUserId !== identity.id && identity.role_name !== 'PLATFORM_ADMIN') {
    fail(event, 403, 'FORBIDDEN', 'Anda tidak memiliki akses untuk memperbarui profil pengguna lain.')
  }

  let payload: EditableUserProfile
  try {
    payload = parseEditableUserProfile(rawBody)
  } catch (error) {
    if (error instanceof ProfileUpdateValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data profil tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }
  const ifMatch = getHeader(event, 'if-match')

  if (!ifMatch || !/^"[^"\r\n]{20,40}"$/.test(ifMatch)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Header If-Match wajib berisi ETag profil yang valid.', [
      { field: 'If-Match', code: 'REQUIRED', message: 'Muat ulang profil sebelum menyimpan perubahan.' },
    ])
  }

  const supabase = createSupabaseServerClient(event)
  const { data: current, error: currentError } = await supabase
    .from('users')
    .select('id, updated_at')
    .eq('id', targetUserId)
    .maybeSingle()

  if (currentError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Profil pengguna tidak dapat dimuat saat ini.')
  if (!current) fail(event, 404, 'NOT_FOUND', 'Profil pengguna tidak ditemukan.')
  if (profileEtag(String(current.updated_at)) !== ifMatch) {
    fail(event, 409, 'CONFLICT', 'Profil telah berubah. Muat ulang sebelum mencoba kembali.')
  }

  const { data: updated, error: updateError } = await supabase
    .from('users')
    .update(payload)
    .eq('id', targetUserId)
    .eq('updated_at', current.updated_at)
    .select('id, username, full_name, email, phone, role_id, facility_id, region_id, is_active, is_first_login, is_super_admin, last_login_at, created_at, updated_at, roles!inner(role_name, display_name)')
    .maybeSingle()

  if (updateError) {
    if (updateError.code === '42501') {
      fail(event, 403, 'FORBIDDEN', 'Perubahan profil tidak diizinkan.')
    }
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Profil pengguna tidak dapat diperbarui saat ini.')
  }
  if (!updated) fail(event, 409, 'CONFLICT', 'Profil telah berubah. Muat ulang sebelum mencoba kembali.')

  const row = updated as unknown as ProfileRow
  setHeader(event, 'ETag', profileEtag(String(row.updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')

  // The database row trigger writes exactly one audit entry for this mutation.
  // Do not add a second service-role audit row here.
  return ok(event, {
    id: row.id,
    username: row.username,
    full_name: row.full_name,
    email: row.email,
    phone: row.phone,
    role: { id: row.role_id, name: row.roles?.role_name, display_name: row.roles?.display_name },
    facility_id: row.facility_id,
    region_id: row.region_id,
    is_active: row.is_active,
    is_first_login: row.is_first_login,
    is_super_admin: row.is_super_admin,
    last_login_at: row.last_login_at,
    created_at: row.created_at,
    updated_at: row.updated_at,
  })
}
