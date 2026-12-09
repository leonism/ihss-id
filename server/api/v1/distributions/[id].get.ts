import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { distributionEtag, isDistributionUuid } from '../../../utils/distributions'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'distribution.read')
  const id = getRouterParam(event, 'id') || ''
  if (!isDistributionUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID distribusi tidak valid.')

  const { data, error } = await createSupabaseServerClient(event).from('distributions')
    .select('id, batch_code, resi_number, carrier, facility_id, dispatch_date, estimated_delivery_date, actual_delivery_date, status, receiver_name, receiver_jabatan, receiver_phone, receiver_email, receiver_notes, receipt_object_path, created_by, created_at, updated_at, facility:facilities(id, name, facility_code, address), distribution_items(id, created_at, equipment:equipment(id, product_code, serial_number, product_name, status, facility_id, category:equipment_categories(category_name)))')
    .eq('id', id)
    .maybeSingle()
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Detail distribusi tidak dapat dimuat.')
  if (!data) fail(event, 404, 'NOT_FOUND', 'Distribusi tidak ditemukan atau berada di luar cakupan Anda.')

  setHeader(event, 'ETag', distributionEtag(String(data.updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, data)
})
