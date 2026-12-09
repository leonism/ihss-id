import { fail, ok, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { EquipmentValidationError, equipmentEtag, isEquipmentUuid, parseEquipmentPatch } from '../../../utils/equipment'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'equipment.update')
  requireCsrf(event)

  const id = getRouterParam(event, 'id') || ''
  if (!isEquipmentUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID peralatan tidak valid.')

  let payload
  try {
    payload = parseEquipmentPatch(await readBody(event).catch(() => null))
  } catch (error) {
    if (error instanceof EquipmentValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data peralatan tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  const ifMatch = getHeader(event, 'if-match')
  if (!ifMatch || !/^"[^"\r\n]{20,40}"$/.test(ifMatch)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Header If-Match wajib berisi ETag peralatan yang valid.', [
      { field: 'If-Match', code: 'REQUIRED', message: 'Muat ulang peralatan sebelum menyimpan perubahan.' },
    ])
  }

  const supabase = createSupabaseServerClient(event)
  const { data: current, error: currentError } = await supabase.from('equipment')
    .select('id, updated_at')
    .eq('id', id)
    .maybeSingle()
  if (currentError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Peralatan tidak dapat dimuat saat ini.')
  if (!current) fail(event, 404, 'NOT_FOUND', 'Peralatan tidak ditemukan atau tidak tersedia dalam cakupan Anda.')
  if (equipmentEtag(String(current.updated_at)) !== ifMatch) {
    fail(event, 409, 'CONFLICT', 'Peralatan telah berubah. Muat ulang sebelum mencoba kembali.')
  }

  const { data: updated, error: updateError } = await supabase.from('equipment')
    .update(payload)
    .eq('id', id)
    .eq('updated_at', current.updated_at)
    .select('id, product_code, serial_number, product_name, category_id, facility_id, status, manufacturer, manufacture_date, warranty_expiry, aspak_registered, last_maintenance_at, created_at, updated_at')
    .maybeSingle()

  if (updateError) {
    if (updateError.code === '42501') fail(event, 403, 'FORBIDDEN', 'Perubahan peralatan tidak diizinkan.')
    if (updateError.code === '23503' || updateError.code === '23514') fail(event, 422, 'BUSINESS_RULE_VIOLATION', 'Kategori atau tanggal garansi tidak valid.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Peralatan tidak dapat diperbarui saat ini.')
  }
  if (!updated) fail(event, 409, 'CONFLICT', 'Peralatan telah berubah. Muat ulang sebelum mencoba kembali.')

  setHeader(event, 'ETag', equipmentEtag(String(updated.updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, updated)
})
