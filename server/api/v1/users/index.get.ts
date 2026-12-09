import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { parseUserListQuery, UserQueryValidationError } from '../../../utils/user-query'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'user.read')

  let filters
  try {
    filters = parseUserListQuery(getQuery(event) as Record<string, unknown>)
  } catch (error) {
    if (error instanceof UserQueryValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Filter pengguna tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  const supabase = createSupabaseServerClient(event)
  const [sortField, sortDirection] = filters.sort.startsWith('-')
    ? [filters.sort.slice(1), false] as const
    : [filters.sort, true] as const
  const from = (filters.page - 1) * filters.page_size
  const to = from + filters.page_size - 1

  let request = supabase
    .from('users')
    .select('id, username, full_name, email, phone, role_id, facility_id, region_id, is_active, is_first_login, is_super_admin, last_login_at, created_at, updated_at, roles!inner(role_name, display_name), facilities!users_facility_id_fkey(name, facility_code), regions!users_region_id_fkey(province_name, city_name)', { count: 'exact' })
    .order(sortField, { ascending: sortDirection })
    .order('id', { ascending: true })
    .range(from, to)

  if (filters.role) request = request.eq('roles.role_name', filters.role)
  if (filters.facility_id) request = request.eq('facility_id', filters.facility_id)
  if (filters.region_id) request = request.eq('region_id', filters.region_id)
  if (filters.is_active !== undefined) request = request.eq('is_active', filters.is_active)
  if (filters.q) {
    const term = filters.q.replace(/[\\%_]/g, '')
    request = request.or(`username.ilike.%${term}%,full_name.ilike.%${term}%,email.ilike.%${term}%`)
  }

  const { data, error, count } = await request
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Data pengguna tidak dapat dimuat saat ini.')

  const rows = (data || []) as any[]
  const userIds = rows.map(row => row.id)
  const jurisdictionsByUser = new Map<string, Array<{ level: string; province_code: string; region_id: string | null }>>()
  if (userIds.length > 0) {
    const { data: jurisdictionRows, error: jurisdictionError } = await supabase
      .from('user_jurisdictions')
      .select('user_id, level, province_code, region_id, is_active')
      .in('user_id', userIds)
      .eq('is_active', true)
      .order('created_at', { ascending: true })
    if (jurisdictionError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Cakupan pengguna tidak dapat dimuat saat ini.')
    for (const row of (jurisdictionRows || []) as any[]) {
      const list = jurisdictionsByUser.get(row.user_id) || []
      list.push({ level: row.level, province_code: row.province_code, region_id: row.region_id })
      jurisdictionsByUser.set(row.user_id, list)
    }
  }

  const users = rows.map((row: any) => ({
    id: row.id,
    username: row.username,
    full_name: row.full_name,
    email: row.email,
    phone: row.phone,
    role: { id: row.role_id, name: row.roles?.role_name, display_name: row.roles?.display_name },
    facility: row.facilities
      ? { id: row.facility_id, name: row.facilities.name, facility_code: row.facilities.facility_code }
      : null,
    region: row.regions
      ? { id: row.region_id, province_name: row.regions.province_name, city_name: row.regions.city_name }
      : null,
    jurisdictions: jurisdictionsByUser.get(row.id) || [],
    facility_id: row.facility_id,
    region_id: row.region_id,
    is_active: row.is_active,
    is_first_login: row.is_first_login,
    is_super_admin: row.is_super_admin,
    last_login_at: row.last_login_at,
    created_at: row.created_at,
    updated_at: row.updated_at,
  }))

  const total = count ?? 0
  setResponseStatus(event, 200)
  return {
    success: true,
    data: users,
    meta: {
      ...meta(event),
      pagination: {
        page: filters.page,
        page_size: filters.page_size,
        total,
        total_pages: total === 0 ? 0 : Math.ceil(total / filters.page_size),
      },
    },
  }
})
