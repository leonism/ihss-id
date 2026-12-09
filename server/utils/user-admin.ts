import type { H3Event } from 'h3'
import { fail, ok } from './auth-contract'
import { profileEtag } from './profile-update'
import { createSupabaseServerClient } from './supabase'

export type UserAdminRole =
  | 'FACILITY_ADMIN'
  | 'FIELD_ENGINEER'
  | 'PLATFORM_ADMIN'
  | 'DINAS_KESEHATAN'
  | 'KEMENKES'

export type UserJurisdiction = {
  level: 'PROVINCE' | 'CITY'
  province_code: string
  region_id: string | null
}

export type UserScopeMutation = {
  role_name?: UserAdminRole
  facility_id: string | null
  region_id: string | null
  jurisdictions: UserJurisdiction[]
  assignment_facility_ids: string[]
  reason: string
}

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const ROLE_NAMES = new Set<UserAdminRole>([
  'FACILITY_ADMIN',
  'FIELD_ENGINEER',
  'PLATFORM_ADMIN',
  'DINAS_KESEHATAN',
  'KEMENKES',
])
const JURISDICTION_KEYS = new Set(['level', 'province_code', 'region_id'])

export class UserAdminValidationError extends Error {
  constructor(readonly field: string, message: string) {
    super(message)
    this.name = 'UserAdminValidationError'
  }
}

function bodyRecord(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new UserAdminValidationError('body', 'must be an object')
  }
  return value as Record<string, unknown>
}

function parseReason(value: unknown): string {
  if (typeof value !== 'string') throw new UserAdminValidationError('reason', 'is required')
  const reason = value.trim()
  if (reason.length < 8 || reason.length > 500) {
    throw new UserAdminValidationError('reason', 'must contain 8-500 characters')
  }
  return reason
}

function parseRole(value: unknown): UserAdminRole {
  if (typeof value !== 'string' || !ROLE_NAMES.has(value as UserAdminRole)) {
    throw new UserAdminValidationError('role_name', 'must be one of the five supported roles')
  }
  return value as UserAdminRole
}

function parseNullableUuid(value: unknown, field: string): string | null {
  if (value === null || value === '') return null
  if (typeof value !== 'string' || !UUID_PATTERN.test(value)) {
    throw new UserAdminValidationError(field, 'must be a valid UUID or null')
  }
  return value.toLowerCase()
}

export function parseRoleMutation(value: unknown): { role_name: UserAdminRole; reason: string } {
  const body = bodyRecord(value)
  const allowed = new Set(['role_name', 'reason'])
  const extra = Object.keys(body).find(key => !allowed.has(key))
  if (extra) throw new UserAdminValidationError(extra, 'is not an allowed field')
  return {
    role_name: parseRole(body.role_name),
    reason: parseReason(body.reason),
  }
}

export function parseScopeMutation(value: unknown): UserScopeMutation {
  const body = bodyRecord(value)
  const allowed = new Set([
    'role_name',
    'facility_id',
    'region_id',
    'jurisdictions',
    'assignment_facility_ids',
    'reason',
  ])
  const extra = Object.keys(body).find(key => !allowed.has(key))
  if (extra) throw new UserAdminValidationError(extra, 'is not an allowed field')

  const roleName = body.role_name === undefined ? undefined : parseRole(body.role_name)
  const facilityId = parseNullableUuid(body.facility_id, 'facility_id')
  const regionId = parseNullableUuid(body.region_id, 'region_id')

  if (!Array.isArray(body.jurisdictions) || body.jurisdictions.length > 500) {
    throw new UserAdminValidationError('jurisdictions', 'must be an array of at most 500 entries')
  }
  const jurisdictions = body.jurisdictions.map((item, index): UserJurisdiction => {
    const row = bodyRecord(item)
    const extraKey = Object.keys(row).find(key => !JURISDICTION_KEYS.has(key))
    if (extraKey) {
      throw new UserAdminValidationError(`jurisdictions[${index}].${extraKey}`, 'is not an allowed field')
    }
    if (row.level !== 'PROVINCE' && row.level !== 'CITY') {
      throw new UserAdminValidationError(`jurisdictions[${index}].level`, 'must be PROVINCE or CITY')
    }
    const provinceCode = typeof row.province_code === 'string' ? row.province_code.trim() : ''
    if (!/^\d{1,10}$/.test(provinceCode)) {
      throw new UserAdminValidationError(`jurisdictions[${index}].province_code`, 'must be a numeric geography code')
    }
    const jurisdictionRegionId = parseNullableUuid(row.region_id, `jurisdictions[${index}].region_id`)
    if (row.level === 'PROVINCE' && jurisdictionRegionId !== null) {
      throw new UserAdminValidationError(`jurisdictions[${index}].region_id`, 'must be null for a province')
    }
    if (row.level === 'CITY' && jurisdictionRegionId === null) {
      throw new UserAdminValidationError(`jurisdictions[${index}].region_id`, 'is required for a city')
    }
    return {
      level: row.level,
      province_code: provinceCode,
      region_id: jurisdictionRegionId,
    }
  })

  const jurisdictionKeys = jurisdictions.map(row => row.level === 'PROVINCE'
    ? `P:${row.province_code}`
    : `C:${row.region_id}`)
  if (new Set(jurisdictionKeys).size !== jurisdictionKeys.length) {
    throw new UserAdminValidationError('jurisdictions', 'must not contain duplicate entries')
  }

  if (!Array.isArray(body.assignment_facility_ids) || body.assignment_facility_ids.length > 500) {
    throw new UserAdminValidationError('assignment_facility_ids', 'must be an array of at most 500 UUIDs')
  }
  const assignmentFacilityIds = body.assignment_facility_ids.map((value, index) => {
    if (typeof value !== 'string' || !UUID_PATTERN.test(value)) {
      throw new UserAdminValidationError(`assignment_facility_ids[${index}]`, 'must be a valid facility UUID')
    }
    return value.toLowerCase()
  })
  if (new Set(assignmentFacilityIds).size !== assignmentFacilityIds.length) {
    throw new UserAdminValidationError('assignment_facility_ids', 'must not contain duplicates')
  }

  return {
    ...(roleName ? { role_name: roleName } : {}),
    facility_id: facilityId,
    region_id: regionId,
    jurisdictions,
    assignment_facility_ids: assignmentFacilityIds,
    reason: parseReason(body.reason),
  }
}

export function parseIfMatch(event: H3Event): string {
  const value = getHeader(event, 'if-match') || ''
  if (!/^"[^"\r\n]{20,40}"$/.test(value)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Header If-Match wajib berisi ETag pengguna yang valid.')
  }
  const timestamp = value.slice(1, -1)
  if (!Number.isFinite(Date.parse(timestamp))) {
    fail(event, 400, 'VALIDATION_ERROR', 'Header If-Match tidak valid.')
  }
  return timestamp
}

function mapRpcError(event: H3Event, error: { code?: string; message?: string }): never {
  const code = error.code || ''
  const message = error.message || ''
  if (code === 'P0002' || message.includes('USER_NOT_FOUND')) {
    fail(event, 404, 'NOT_FOUND', 'Pengguna tidak ditemukan.')
  }
  if (code === '40001' || message.includes('USER_VERSION_CONFLICT')) {
    fail(event, 409, 'CONFLICT', 'Data pengguna telah berubah. Muat ulang sebelum mencoba kembali.')
  }
  if (code === '23505') {
    fail(event, 409, 'CONFLICT', 'Perubahan pengguna bertentangan dengan data yang sudah ada.')
  }
  if (message.includes('LAST_SUPER_ADMIN_REQUIRED')) {
    fail(event, 422, 'BUSINESS_RULE_VIOLATION', 'Peran, cakupan, atau status pengguna tidak memenuhi aturan.')
  }
  if (code === '42501') {
    fail(event, 403, 'FORBIDDEN', 'Perubahan pengguna tidak diizinkan.')
  }
  if (code === '22023' || code === '23503' || code === '23514'
    || message.includes('USER_ROLE_SCOPE_INCOMPATIBLE')
  ) {
    fail(event, 422, 'BUSINESS_RULE_VIOLATION', 'Peran, cakupan, atau status pengguna tidak memenuhi aturan.')
  }
  fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Perubahan administrasi pengguna tidak dapat diselesaikan saat ini.')
}

async function callAdminMutation(
  event: H3Event,
  functionName: 'assign_user_role' | 'update_user_scope' | 'set_user_active_state',
  args: Record<string, unknown>,
) {
  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.rpc(functionName, args)
  if (error) mapRpcError(event, error)
  if (!data || typeof data !== 'object' || !('id' in data) || typeof (data as any).updated_at !== 'string') {
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Respons perubahan pengguna tidak lengkap.')
  }
  setHeader(event, 'ETag', profileEtag(String((data as any).updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, data)
}

export function assignUserRole(
  event: H3Event,
  targetUserId: string,
  payload: { role_name: UserAdminRole; reason: string },
) {
  return callAdminMutation(event, 'assign_user_role', {
    p_target_user_id: targetUserId,
    p_role_name: payload.role_name,
    p_reason: payload.reason,
    p_expected_updated_at: parseIfMatch(event),
  })
}

export function updateUserScope(
  event: H3Event,
  targetUserId: string,
  payload: UserScopeMutation,
) {
  return callAdminMutation(event, 'update_user_scope', {
    p_target_user_id: targetUserId,
    p_role_name: payload.role_name ?? null,
    p_facility_id: payload.facility_id,
    p_region_id: payload.region_id,
    p_jurisdictions: payload.jurisdictions,
    p_assignment_facility_ids: payload.assignment_facility_ids,
    p_reason: payload.reason,
    p_expected_updated_at: parseIfMatch(event),
  })
}

export function setUserActiveState(
  event: H3Event,
  targetUserId: string,
  active: boolean,
  reason: string,
) {
  return callAdminMutation(event, 'set_user_active_state', {
    p_target_user_id: targetUserId,
    p_is_active: active,
    p_reason: reason,
    p_expected_updated_at: parseIfMatch(event),
  })
}

export function parseLifecycleReason(value: unknown): string {
  const body = bodyRecord(value)
  if (Object.keys(body).some(key => key !== 'reason')) {
    const extra = Object.keys(body).find(key => key !== 'reason')!
    throw new UserAdminValidationError(extra, 'is not an allowed field')
  }
  return parseReason(body.reason)
}

export function raiseUserAdminValidationError(event: H3Event, error: unknown): never {
  if (error instanceof UserAdminValidationError) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data administrasi pengguna tidak valid.', [
      { field: error.field, code: 'INVALID_VALUE', message: error.message },
    ])
  }
  throw error
}
