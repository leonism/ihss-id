import type { UserRoleName } from './user-query'

export type UserJurisdictionInput = {
  level: 'PROVINCE' | 'CITY'
  province_code: string
  region_id: string | null
}

export type UserProvisioningPayload = {
  username: string
  full_name: string
  email: string
  phone: string | null
  role_name: UserRoleName
  facility_id: string | null
  region_id: string | null
  jurisdictions: UserJurisdictionInput[]
  assignment_facility_ids: string[]
}

export class UserProvisioningValidationError extends Error {
  constructor(readonly field: string, message: string) {
    super(message)
    this.name = 'UserProvisioningValidationError'
  }
}

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const ROLE_NAMES = new Set<UserRoleName>([
  'FACILITY_ADMIN',
  'FIELD_ENGINEER',
  'PLATFORM_ADMIN',
  'DINAS_KESEHATAN',
  'KEMENKES',
])
const ROOT_FIELDS = new Set([
  'username',
  'full_name',
  'email',
  'phone',
  'role_name',
  'facility_id',
  'region_id',
  'jurisdictions',
  'assignment_facility_ids',
])
const JURISDICTION_FIELDS = new Set(['level', 'province_code', 'region_id'])

function record(value: unknown, field: string): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new UserProvisioningValidationError(field, 'must be an object')
  }
  return value as Record<string, unknown>
}

function nullableUuid(value: unknown, field: string): string | null {
  if (value === undefined || value === null || value === '') return null
  if (typeof value !== 'string' || !UUID_PATTERN.test(value)) {
    throw new UserProvisioningValidationError(field, 'must be a valid UUID or null')
  }
  return value.toLowerCase()
}

function parseJurisdictions(value: unknown): UserJurisdictionInput[] {
  if (value === undefined || value === null) return []
  if (!Array.isArray(value) || value.length > 500) {
    throw new UserProvisioningValidationError('jurisdictions', 'must be an array of at most 500 entries')
  }

  const result = value.map<UserJurisdictionInput>((item, index) => {
    const entry = record(item, `jurisdictions[${index}]`)
    for (const key of Object.keys(entry)) {
      if (!JURISDICTION_FIELDS.has(key)) {
        throw new UserProvisioningValidationError(`jurisdictions[${index}].${key}`, 'is not an allowed field')
      }
    }

    const level = entry.level
    if (level !== 'PROVINCE' && level !== 'CITY') {
      throw new UserProvisioningValidationError(`jurisdictions[${index}].level`, 'must be PROVINCE or CITY')
    }

    const provinceCode = typeof entry.province_code === 'string' ? entry.province_code.trim() : ''
    if (!/^\d{1,10}$/.test(provinceCode)) {
      throw new UserProvisioningValidationError(`jurisdictions[${index}].province_code`, 'must be a numeric geography code')
    }

    const regionId = nullableUuid(entry.region_id, `jurisdictions[${index}].region_id`)
    if (level === 'PROVINCE' && regionId !== null) {
      throw new UserProvisioningValidationError(`jurisdictions[${index}].region_id`, 'must be null for PROVINCE jurisdiction')
    }
    if (level === 'CITY' && regionId === null) {
      throw new UserProvisioningValidationError(`jurisdictions[${index}].region_id`, 'is required for CITY jurisdiction')
    }

    return { level, province_code: provinceCode, region_id: regionId }
  })

  const keys = result.map(item => item.level === 'PROVINCE'
    ? `PROVINCE:${item.province_code}`
    : `CITY:${item.region_id}`)
  if (new Set(keys).size !== keys.length) {
    throw new UserProvisioningValidationError('jurisdictions', 'must not contain duplicate jurisdiction entries')
  }
  return result
}

function parseAssignments(value: unknown): string[] {
  if (value === undefined || value === null) return []
  if (!Array.isArray(value) || value.length > 500) {
    throw new UserProvisioningValidationError('assignment_facility_ids', 'must be an array of at most 500 UUIDs')
  }
  const result = value.map((item, index) => {
    if (typeof item !== 'string' || !UUID_PATTERN.test(item)) {
      throw new UserProvisioningValidationError(`assignment_facility_ids[${index}]`, 'must be a valid UUID')
    }
    return item.toLowerCase()
  })
  if (new Set(result).size !== result.length) {
    throw new UserProvisioningValidationError('assignment_facility_ids', 'must not contain duplicate facility IDs')
  }
  return result
}

export function parseUserProvisioningPayload(input: unknown): UserProvisioningPayload {
  const body = record(input, 'body')
  for (const key of Object.keys(body)) {
    if (!ROOT_FIELDS.has(key)) {
      throw new UserProvisioningValidationError(key, 'is not an allowed field')
    }
  }

  const username = typeof body.username === 'string' ? body.username.trim().toUpperCase() : ''
  if (!/^[A-Z0-9][A-Z0-9._-]{2,99}$/.test(username)) {
    throw new UserProvisioningValidationError('username', 'must be 3-100 letters, numbers, dots, underscores or hyphens')
  }

  const fullName = typeof body.full_name === 'string' ? body.full_name.trim() : ''
  if (!fullName || fullName.length > 200) {
    throw new UserProvisioningValidationError('full_name', 'must contain 1-200 characters')
  }

  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : ''
  if (email.length > 200 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new UserProvisioningValidationError('email', 'must be a valid email address of at most 200 characters')
  }

  if (body.phone !== undefined && body.phone !== null && typeof body.phone !== 'string') {
    throw new UserProvisioningValidationError('phone', 'must be a string or null')
  }
  const phoneValue = typeof body.phone === 'string' ? body.phone.trim() : ''
  const phone = phoneValue || null
  if (phone !== null && (phone.length > 20 || !/^[+0-9().\s-]{6,20}$/.test(phone))) {
    throw new UserProvisioningValidationError('phone', 'must be a valid phone number of at most 20 characters')
  }

  if (typeof body.role_name !== 'string' || !ROLE_NAMES.has(body.role_name as UserRoleName)) {
    throw new UserProvisioningValidationError('role_name', 'must be one of the five supported application roles')
  }
  const roleName = body.role_name as UserRoleName
  const facilityId = nullableUuid(body.facility_id, 'facility_id')
  const regionId = nullableUuid(body.region_id, 'region_id')
  const jurisdictions = parseJurisdictions(body.jurisdictions)
  const assignmentFacilityIds = parseAssignments(body.assignment_facility_ids)

  if (roleName === 'FACILITY_ADMIN') {
    if (!facilityId || regionId || jurisdictions.length || assignmentFacilityIds.length) {
      throw new UserProvisioningValidationError('facility_id', 'FACILITY_ADMIN requires one facility and no other scope fields')
    }
  } else if (roleName === 'FIELD_ENGINEER') {
    if (facilityId || regionId || jurisdictions.length) {
      throw new UserProvisioningValidationError('assignment_facility_ids', 'FIELD_ENGINEER uses facility assignments only')
    }
  } else if (roleName === 'DINAS_KESEHATAN') {
    if (facilityId || regionId || assignmentFacilityIds.length || jurisdictions.length === 0) {
      throw new UserProvisioningValidationError('jurisdictions', 'DINAS_KESEHATAN requires at least one province or city jurisdiction and no facility assignment')
    }
  } else if (facilityId || regionId || jurisdictions.length || assignmentFacilityIds.length) {
    throw new UserProvisioningValidationError('role_name', 'National roles cannot have facility or regional scope assignments')
  }

  return {
    username,
    full_name: fullName,
    email,
    phone,
    role_name: roleName,
    facility_id: facilityId,
    region_id: regionId,
    jurisdictions,
    assignment_facility_ids: assignmentFacilityIds,
  }
}
