import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { profileEtag } from '../../../utils/profile-update'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'user.read')

  const id = getRouterParam(event, 'id') || ''
  if (!UUID_PATTERN.test(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID pengguna tidak valid.')

  const supabase = createSupabaseServerClient(event)
  const { data: row, error } = await supabase
    .from('users')
    .select('id, username, full_name, email, phone, role_id, facility_id, region_id, is_active, is_first_login, is_super_admin, last_login_at, created_at, updated_at, roles!inner(role_name, display_name)')
    .eq('id', id)
    .maybeSingle()

  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Data pengguna tidak dapat dimuat saat ini.')
  if (!row) fail(event, 404, 'NOT_FOUND', 'Pengguna tidak ditemukan.')

  const [{ data: jurisdictions, error: jurisdictionError }, { data: assignments, error: assignmentError }] = await Promise.all([
    supabase.from('user_jurisdictions').select('id, level, province_code, region_id, is_active').eq('user_id', id).order('created_at', { ascending: true }),
    supabase.from('engineer_facility_assignments').select('id, facility_id, is_active, assigned_at').eq('user_id', id).order('assigned_at', { ascending: true }),
  ])
  if (jurisdictionError || assignmentError) {
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Scope pengguna tidak dapat dimuat saat ini.')
  }

  const user = {
    id: row.id,
    username: row.username,
    full_name: row.full_name,
    email: row.email,
    phone: row.phone,
    role: { id: row.role_id, name: (row as any).roles?.role_name, display_name: (row as any).roles?.display_name },
    facility_id: row.facility_id,
    region_id: row.region_id,
    is_active: row.is_active,
    is_first_login: row.is_first_login,
    is_super_admin: row.is_super_admin,
    last_login_at: row.last_login_at,
    created_at: row.created_at,
    updated_at: row.updated_at,
    jurisdictions: jurisdictions || [],
    facility_assignments: assignments || [],
  }

  setHeader(event, 'ETag', profileEtag(String(row.updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, user)
})
