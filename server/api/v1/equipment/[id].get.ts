import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { isEquipmentUuid } from '../../../utils/equipment'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'equipment.read')
  const id = getRouterParam(event, 'id') || ''
  if (!isEquipmentUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID peralatan tidak valid.')

  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.from('equipment')
    .select('id, product_code, serial_number, product_name, category_id, facility_id, status, manufacturer, manufacture_date, warranty_expiry, aspak_registered, qr_code_object_path, last_maintenance_at, maintenance_counter, notes, created_at, updated_at, category:equipment_categories(category_name, maintenance_interval_days, default_maintenance_type), facility:facilities(name, facility_code, facility_type)')
    .eq('id', id)
    .maybeSingle()

  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Detail peralatan tidak dapat dimuat saat ini.')
  if (!data) fail(event, 404, 'NOT_FOUND', 'Peralatan tidak ditemukan atau tidak tersedia dalam cakupan Anda.')

  const { data: history, error: historyError, count } = await supabase.from('equipment_status_history')
    .select('id, from_status, to_status, reason, actor_type, created_at', { count: 'exact' })
    .eq('equipment_id', id)
    .order('created_at', { ascending: false })
    .order('id', { ascending: false })
    .limit(5)
  if (historyError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Riwayat status peralatan tidak dapat dimuat saat ini.')

  return ok(event, {
    ...data,
    status_history_summary: { total: count ?? 0, recent: history || [] },
  })
})
