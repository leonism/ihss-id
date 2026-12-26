import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'training.read')
  const query = getQuery(event)
  const page = Math.max(1, Math.min(10000, Number(query.page) || 1))
  const pageSize = Math.max(1, Math.min(100, Number(query.page_size) || 25))
  const { data, error, count } = await createSupabaseServerClient(event).from('trainings')
    .select('id, reference_code, equipment_id, facility_id, trainer_name, scheduled_date, actual_date, status, training_doc_object_path, notes, participants, attendance, verified_by, verified_at, created_at, equipment:equipment(serial_number, product_name)', { count: 'exact' })
    .order('created_at', { ascending: false }).range((page - 1) * pageSize, page * pageSize - 1)
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Daftar pelatihan tidak dapat dimuat.')
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, { items: data || [], pagination: { page, page_size: pageSize, total: count || 0, total_pages: Math.ceil((count || 0) / pageSize) } })
})
