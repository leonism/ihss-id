import { fail, meta } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'
import { isEquipmentUuid, parseEquipmentPage, EquipmentValidationError } from '../../../../utils/equipment'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'equipment.read')
  const id = getRouterParam(event, 'id') || ''
  if (!isEquipmentUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID peralatan tidak valid.')

  const query = getQuery(event) as Record<string, unknown>
  for (const [key, value] of Object.entries(query)) {
    if (!['page', 'page_size'].includes(key) || typeof value !== 'string') {
      fail(event, 400, 'VALIDATION_ERROR', 'Parameter riwayat tidak valid.', [{ field: key, code: 'INVALID_VALUE', message: 'Invalid query parameter' }])
    }
  }

  let page: number
  let pageSize: number
  try {
    page = parseEquipmentPage(query.page, 1, 1000000)
    pageSize = parseEquipmentPage(query.page_size, 25, 100)
  } catch (error) {
    if (error instanceof EquipmentValidationError) fail(event, 400, 'VALIDATION_ERROR', 'Pagination tidak valid.')
    throw error
  }

  const supabase = createSupabaseServerClient(event)
  const { data: equipment, error: equipmentError } = await supabase.from('equipment')
    .select('id')
    .eq('id', id)
    .maybeSingle()
  if (equipmentError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Riwayat peralatan tidak dapat dimuat saat ini.')
  if (!equipment) fail(event, 404, 'NOT_FOUND', 'Peralatan tidak ditemukan atau tidak tersedia dalam cakupan Anda.')

  const from = (page - 1) * pageSize
  const { data, error, count } = await supabase.from('equipment_status_history')
    .select('id, changed_by, actor_type, from_status, to_status, reason, reference_type, reference_id, created_at', { count: 'exact' })
    .eq('equipment_id', id)
    .order('created_at', { ascending: false })
    .order('id', { ascending: false })
    .range(from, from + pageSize - 1)
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Riwayat peralatan tidak dapat dimuat saat ini.')

  const total = count ?? 0
  return {
    success: true,
    data: data || [],
    meta: { ...meta(event), pagination: { page, page_size: pageSize, total, total_pages: total === 0 ? 0 : Math.ceil(total / pageSize) } },
  }
})
