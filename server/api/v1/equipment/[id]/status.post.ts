import { fail, ok, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'
import {
  EquipmentValidationError, equipmentEtag, isEquipmentUuid, mapEquipmentTransitionError,
  parseEquipmentStatusInput,
} from '../../../../utils/equipment'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'equipment.status.transition')
  requireCsrf(event)

  const id = getRouterParam(event, 'id') || ''
  if (!isEquipmentUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID peralatan tidak valid.')

  let payload
  try {
    payload = parseEquipmentStatusInput(await readBody(event).catch(() => null))
  } catch (error) {
    if (error instanceof EquipmentValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data perubahan status tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  const ifMatch = getHeader(event, 'if-match')
  if (!ifMatch || !/^"[^"\r\n]{20,40}"$/.test(ifMatch)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Header If-Match wajib berisi ETag peralatan yang valid.')
  }

  const supabase = createSupabaseServerClient(event)
  const { data: current, error: currentError } = await supabase.from('equipment')
    .select('id, status, updated_at')
    .eq('id', id)
    .maybeSingle()
  if (currentError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Status peralatan tidak dapat dimuat saat ini.')
  if (!current) fail(event, 404, 'NOT_FOUND', 'Peralatan tidak ditemukan atau tidak tersedia dalam cakupan Anda.')
  if (equipmentEtag(String(current.updated_at)) !== ifMatch) {
    fail(event, 409, 'CONFLICT', 'Status peralatan telah berubah. Muat ulang sebelum mencoba kembali.')
  }

  if (payload.to_status === current.status) {
    fail(event, 409, 'INVALID_TRANSITION', 'Peralatan sudah berada pada status yang dipilih.')
  }

  const { data, error } = await supabase.rpc('transition_equipment', {
    p_equipment_id: id,
    p_to_status: payload.to_status,
    p_reason: payload.reason,
    p_expected_updated_at: current.updated_at,
    p_reference_type: payload.reference_type,
    p_reference_id: payload.reference_id,
  })

  if (error) {
    const mapped = mapEquipmentTransitionError(error)
    if (mapped === 'FORBIDDEN') fail(event, 403, 'FORBIDDEN', 'Perubahan status peralatan tidak diizinkan.')
    if (mapped === 'INVALID_TRANSITION') fail(event, 409, 'INVALID_TRANSITION', 'Perubahan status tidak sesuai alur siklus hidup peralatan.')
    if (mapped === 'LIFECYCLE_GATE') fail(event, 422, 'BUSINESS_RULE_VIOLATION', 'Tahap sebelumnya belum memenuhi persyaratan siklus hidup.')
    if (mapped === 'BUSINESS_RULE_VIOLATION') fail(event, 422, 'BUSINESS_RULE_VIOLATION', 'Alasan atau referensi perubahan status tidak memenuhi aturan.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Status peralatan tidak dapat diperbarui saat ini.')
  }

  const updated = Array.isArray(data) ? data[0] : data
  if (!updated) {
    const { data: latest, error: latestError } = await supabase.from('equipment')
      .select('id')
      .eq('id', id)
      .maybeSingle()
    if (latestError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Status peralatan tidak dapat diperbarui saat ini.')
    if (!latest) fail(event, 404, 'NOT_FOUND', 'Peralatan tidak ditemukan atau tidak tersedia dalam cakupan Anda.')
    fail(event, 409, 'CONFLICT', 'Peralatan telah berubah. Muat ulang sebelum mencoba kembali.')
  }

  setHeader(event, 'ETag', equipmentEtag(String(updated.updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, updated)
})
