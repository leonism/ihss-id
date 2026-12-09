import { claimIdempotency, completeIdempotency, releaseIdempotency } from '../../../../utils/idempotency'
import type { IdempotencyClaim, IdempotencyDecision } from '../../../../utils/idempotency'
import { fail, meta, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'
import {
  DistributionValidationError, distributionEtag, isDistributionUuid, mapDistributionError,
  parseDistributionReceipt,
} from '../../../../utils/distributions'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'distribution.receipt.confirm')
  requireCsrf(event)
  const id = getRouterParam(event, 'id') || ''
  if (!isDistributionUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID distribusi tidak valid.')

  let payload
  try {
    payload = parseDistributionReceipt(await readBody(event).catch(() => null))
  } catch (error) {
    if (error instanceof DistributionValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data tanda terima tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  const supabase = createSupabaseServerClient(event)
  const { data: current, error: currentError } = await supabase.from('distributions')
    .select('id, updated_at, status, dispatch_date')
    .eq('id', id)
    .maybeSingle()
  if (currentError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Distribusi tidak dapat dimuat.')
  if (!current) fail(event, 404, 'NOT_FOUND', 'Distribusi tidak ditemukan atau berada di luar cakupan Anda.')
  if (current.status !== 'ON_DELIVERY') fail(event, 409, 'INVALID_TRANSITION', 'Tanda terima hanya dapat dikonfirmasi satu kali.')
  if (payload.actual_delivery_date < current.dispatch_date) {
    fail(event, 400, 'VALIDATION_ERROR', 'Tanggal penerimaan tidak boleh lebih awal dari tanggal pengiriman.')
  }

  const ifMatch = getHeader(event, 'if-match')
  if (ifMatch && distributionEtag(String(current.updated_at)) !== ifMatch) {
    fail(event, 409, 'CONFLICT', 'Distribusi telah berubah. Muat ulang sebelum mengonfirmasi.')
  }
  const key = getHeader(event, 'idempotency-key')
  if (!key) fail(event, 400, 'VALIDATION_ERROR', 'Header Idempotency-Key wajib diisi.')

  let decision: IdempotencyDecision
  try {
    decision = await claimIdempotency(event, identity, 'distributions.receipt.confirm.v1', key, {
      distribution_id: id,
      ...payload,
      expected_updated_at: ifMatch ? current.updated_at : null,
    })
  } catch (error) {
    if (error instanceof TypeError) fail(event, 400, 'VALIDATION_ERROR', 'Idempotency-Key tidak valid.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan idempotensi tanda terima tidak tersedia.')
  }
  if (decision.status === 'REPLAY') {
    setResponseStatus(event, decision.responseStatus)
    setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
    return decision.responseBody
  }
  if (decision.status === 'CONFLICT') fail(event, 409, 'CONFLICT', 'Idempotency-Key digunakan untuk tanda terima yang berbeda.')
  if (decision.status === 'IN_PROGRESS') {
    setHeader(event, 'Retry-After', String(decision.retryAfterSeconds))
    fail(event, 409, 'IN_PROGRESS', 'Konfirmasi tanda terima masih diproses.')
  }
  if (decision.status === 'RECONCILIATION_REQUIRED') {
    fail(event, 409, 'RECONCILIATION_REQUIRED', 'Konfirmasi sebelumnya memerlukan rekonsiliasi. Periksa status distribusi sebelum mencoba kembali.')
  }

  const claim = decision as IdempotencyClaim
  const { data, error } = await supabase.rpc('confirm_distribution_receipt', {
    p_distribution_id: id,
    p_actual_delivery_date: payload.actual_delivery_date,
    p_receiver_name: payload.receiver_name,
    p_receiver_jabatan: payload.receiver_jabatan,
    p_receiver_phone: payload.receiver_phone,
    p_receiver_email: payload.receiver_email,
    p_receiver_notes: payload.receiver_notes,
    p_receipt_file_id: payload.receipt_file_id,
    p_expected_updated_at: ifMatch ? current.updated_at : null,
  })
  if (error) {
    try { await releaseIdempotency(event, claim, true, 'DISTRIBUTION_RECEIPT_REJECTED') } catch { /* retain claim */ }
    const code = mapDistributionError(error)
    if (code === 'FORBIDDEN') fail(event, 403, code, 'Konfirmasi tanda terima tidak diizinkan.')
    if (code === 'NOT_FOUND') fail(event, 404, code, 'Distribusi tidak ditemukan.')
    if (code === 'CONFLICT') fail(event, 409, code, 'Distribusi telah berubah. Muat ulang sebelum mencoba kembali.')
    if (code === 'INVALID_TRANSITION') fail(event, 409, code, 'Tanda terima telah dikonfirmasi atau tidak lagi tersedia.')
    if (code === 'BUSINESS_RULE_VIOLATION') fail(event, 422, code, 'Tanda terima atau bukti dokumen tidak memenuhi aturan.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Konfirmasi tanda terima tidak dapat diselesaikan.')
  }
  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object') {
    try { await releaseIdempotency(event, claim, false, 'DISTRIBUTION_RECEIPT_OUTCOME_UNKNOWN') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Hasil konfirmasi tanda terima belum dapat dipastikan. Periksa status distribusi.')
  }
  const body = { success: true, data: row, meta: meta(event) }
  try {
    await completeIdempotency(event, claim, 200, body)
  } catch {
    try { await releaseIdempotency(event, claim, false, 'DISTRIBUTION_RECEIPT_REPLAY_PERSIST_FAILED') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Tanda terima telah diproses, tetapi status replay belum tersimpan. Periksa distribusi sebelum mencoba kembali.')
  }
  setHeader(event, 'ETag', distributionEtag(String((row as { updated_at: string }).updated_at)))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return body
})
