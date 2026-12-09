import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'reference.read')

  const id = getRouterParam(event, 'id') || ''
  if (!UUID_PATTERN.test(id)) {
    fail(event, 400, 'VALIDATION_ERROR', 'ID fasilitas tidak valid.', [
      { field: 'id', code: 'INVALID_VALUE', message: 'Expected a UUID' },
    ])
  }

  const { data, error } = await createSupabaseServerClient(event)
    .from('facilities')
    .select('id, facility_code, name, facility_type, region_id, address, phone, email, aspak_code, is_active, created_at, updated_at, region:regions!facilities_region_id_fkey(id, province_name, province_code, city_name, city_code, district_name, district_code)')
    .eq('id', id)
    .maybeSingle()

  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Data fasilitas tidak dapat dimuat saat ini.')

  // RLS-hidden and nonexistent facilities intentionally share the same response.
  if (!data) fail(event, 404, 'NOT_FOUND', 'Fasilitas tidak ditemukan atau tidak tersedia dalam cakupan Anda.')

  return ok(event, data)
})
