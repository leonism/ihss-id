import { fail, ok, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import {
  DistributionValidationError, distributionEtag, isDistributionUuid, mapDistributionError,
  parseDistributionPatch,
} from '../../../utils/distributions'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'distribution.update')
  requireCsrf(event)
  const id = getRouterParam(event, 'id') || ''
  if (!isDistributionUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID distribusi tidak valid.')

  let payload
  try {
    payload = parseDistributionPatch(await readBody(event).catch(() => null))
  } catch (error) {
    if (error instanceof DistributionValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data distribusi tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  const ifMatch = getHeader(event, 'if-match')
  if (!ifMatch || !/^"[^"\r\n]{20,40}"$/.test(ifMatch)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Header If-Match wajib berisi ETag distribusi.')
  }
  const supabase = createSupabaseServerClient(event)
  const { data: current, error: currentError } = await supabase.from('distributions')
    .select('id, resi_number, carrier, dispatch_date, estimated_delivery_date, updated_at')
    .eq('id', id)
    .maybeSingle()
  if (currentError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Distribusi tidak dapat dimuat.')
  if (!current) fail(event, 404, 'NOT_FOUND', 'Distribusi tidak ditemukan atau berada di luar cakupan Anda.')
  if (distributionEtag(String(current.updated_at)) !== ifMatch) fail(event, 409, 'CONFLICT', 'Distribusi telah berubah. Muat ulang sebelum menyimpan.')

  const resi = payload.resi_number ?? current.resi_number
  const carrier = Object.hasOwn(payload, 'carrier') ? payload.carrier ?? null : current.carrier
  const estimated = Object.hasOwn(payload, 'estimated_delivery_date')
    ? payload.estimated_delivery_date ?? null : current.estimated_delivery_date

  const { data, error } = await supabase.rpc('update_distribution_metadata', {
    p_distribution_id: id,
    p_expected_updated_at: current.updated_at,
    p_resi_number: resi,
    p_carrier: carrier,
    p_estimated_delivery_date: estimated,
  })
  if (error) {
    const code = mapDistributionError(error)
    if (code === 'FORBIDDEN') fail(event, 403, code, 'Perubahan distribusi tidak diizinkan.')
    if (code === 'NOT_FOUND') fail(event, 404, code, 'Distribusi tidak ditemukan.')
    if (code === 'CONFLICT') fail(event, 409, code, 'Distribusi telah berubah. Muat ulang sebelum menyimpan.')
    if (code === 'INVALID_TRANSITION') fail(event, 409, code, 'Distribusi tidak lagi dapat diubah.')
    if (code === 'BUSINESS_RULE_VIOLATION') fail(event, 422, code, 'Data pengiriman tidak memenuhi aturan.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Distribusi tidak dapat diperbarui.')
  }
  const updated = Array.isArray(data) ? data[0] : data
  if (!updated) fail(event, 409, 'CONFLICT', 'Distribusi telah berubah. Muat ulang sebelum menyimpan.')
  setHeader(event, 'ETag', distributionEtag(String((updated as { updated_at: string }).updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, updated)
})
