export const USER_ROLES = [
  'FACILITY_ADMIN',
  'FIELD_ENGINEER',
  'PLATFORM_ADMIN',
  'DINAS_KESEHATAN',
  'KEMENKES',
] as const

export type UserRoleName = typeof USER_ROLES[number]
export type UserListQuery = {
  role?: UserRoleName
  facility_id?: string
  region_id?: string
  is_active?: boolean
  q?: string
  sort: 'full_name' | '-full_name' | 'created_at' | '-created_at'
  page: number
  page_size: number
}

export class UserQueryValidationError extends Error {
  constructor(readonly field: string, message: string) {
    super(message)
    this.name = 'UserQueryValidationError'
  }
}

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const ALLOWED_FILTERS = new Set([
  'role', 'facility_id', 'region_id', 'is_active', 'q', 'sort', 'page', 'page_size',
])

function scalar(query: Record<string, unknown>, key: string): string | undefined {
  const value = query[key]
  if (value === undefined) return undefined
  if (typeof value !== 'string') throw new UserQueryValidationError(key, 'must be a single string value')
  return value
}

function positiveInteger(value: string | undefined, field: string, fallback: number, max: number): number {
  if (value === undefined) return fallback
  if (!/^[1-9]\d*$/.test(value)) throw new UserQueryValidationError(field, 'must be a positive integer')
  const parsed = Number(value)
  if (!Number.isSafeInteger(parsed) || parsed > max) {
    throw new UserQueryValidationError(field, `must not exceed ${max}`)
  }
  return parsed
}

function uuidFilter(value: string | undefined, field: string): string | undefined {
  if (value === undefined) return undefined
  if (!UUID_PATTERN.test(value)) throw new UserQueryValidationError(field, 'must be a valid UUID')
  return value
}

export function parseUserListQuery(input: Record<string, unknown>): UserListQuery {
  for (const key of Object.keys(input)) {
    if (!ALLOWED_FILTERS.has(key)) throw new UserQueryValidationError(key, 'is not an allowed filter')
  }

  const role = scalar(input, 'role')
  if (role !== undefined && !USER_ROLES.includes(role as UserRoleName)) {
    throw new UserQueryValidationError('role', 'is not a supported role')
  }

  const active = scalar(input, 'is_active')
  if (active !== undefined && active !== 'true' && active !== 'false') {
    throw new UserQueryValidationError('is_active', 'must be true or false')
  }

  const q = scalar(input, 'q')?.trim()
  if (q !== undefined && (!q || q.length > 100 || !/^[\p{L}\p{N} @.+-]+$/u.test(q))) {
    throw new UserQueryValidationError('q', 'must be 1-100 safe letters, numbers or email search characters')
  }

  const sort = scalar(input, 'sort') ?? '-created_at'
  if (!['full_name', '-full_name', 'created_at', '-created_at'].includes(sort)) {
    throw new UserQueryValidationError('sort', 'must be full_name, -full_name, created_at or -created_at')
  }

  return {
    ...(role ? { role: role as UserRoleName } : {}),
    ...(input.facility_id !== undefined ? { facility_id: uuidFilter(scalar(input, 'facility_id'), 'facility_id') } : {}),
    ...(input.region_id !== undefined ? { region_id: uuidFilter(scalar(input, 'region_id'), 'region_id') } : {}),
    ...(active !== undefined ? { is_active: active === 'true' } : {}),
    ...(q ? { q } : {}),
    sort: sort as UserListQuery['sort'],
    page: positiveInteger(scalar(input, 'page'), 'page', 1, 1_000_000),
    page_size: positiveInteger(scalar(input, 'page_size'), 'page_size', 25, 100),
  }
}
