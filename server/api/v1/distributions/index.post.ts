import { claimIdempotency, completeIdempotency, releaseIdempotency } from '../../../utils/idempotency'
import type { IdempotencyClaim, IdempotencyDecision } from '../../../utils/idempotency'
import { fail, meta, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import {
  DistributionValidationError, mapDistributionError, parseDistributionCreate,
} from '../../../utils/distributions'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'distribution.create')
  requireCsrf(event)

  let payload
  try {
    payload = parseDistributionCreate(await readBody(event).catch(() => null))
  } catch (error) {
    if (error instanceof DistributionValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data distribusi tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  const key = getHeader(event, 'idempotency-key')
  if (!key) fail(event, 400, 'VALIDATION_ERROR', 'Header Idempotency-Key wajib diisi.')
  let decision: IdempotencyDecision
  try {
    decision = await claimIdempotency(event, identity, 'distributions.create.v1', key, payload)
  } catch (error) {
    if (error instanceof TypeError) fail(event, 400, 'VALIDATION_ERROR', 'Idempotency-Key tidak valid.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan idempotensi distribusi tidak tersedia.')
  }

  if (decision.status === 'REPLAY') {
    setResponseStatus(event, decision.responseStatus)
    const body = decision.responseBody && typeof decision.responseBody === 'object' && !Array.isArray(decision.responseBody)
      ? decision.responseBody as Record<string, unknown> : {}
    const data = body.data && typeof body.data === 'object' ? body.data as Record<string, unknown> : {}
    if (typeof data.id === 'string') setHeader(event, 'Location', '/api/v1/distributions/' + data.id)
    setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
    return body
  }
  if (decision.status === 'CONFLICT') fail(event, 409, 'CONFLICT', 'Idempotency-Key digunakan untuk permintaan yang berbeda.')
  if (decision.status === 'IN_PROGRESS') {
    setHeader(event, 'Retry-After', String(decision.retryAfterSeconds))
    fail(event, 409, 'IN_PROGRESS', 'Pembuatan distribusi masih diproses.')
  }
  if (decision.status === 'RECONCILIATION_REQUIRED') {
    fail(event, 409, 'RECONCILIATION_REQUIRED', 'Permintaan sebelumnya memerlukan rekonsiliasi. Jangan membuat batch ulang.')
  }

  const claim = decision as IdempotencyClaim
  const { data, error } = await createSupabaseServerClient(event).rpc('create_distribution', {
    p_batch_code: payload.batch_code,
    p_resi_number: payload.resi_number,
    p_carrier: payload.carrier,
    p_facility_id: payload.facility_id,
    p_dispatch_date: payload.dispatch_date,
    p_estimated_delivery_date: payload.estimated_delivery_date,
    p_equipment_ids: payload.equipment_ids,
  })

  if (error) {
    try { await releaseIdempotency(event, claim, true, 'DISTRIBUTION_CREATE_REJECTED') } catch { /* retain claim if store is unavailable */ }
    const code = mapDistributionError(error)
    if (code === 'FORBIDDEN') fail(event, 403, code, 'Pembuatan distribusi tidak diizinkan.')
    if (code === 'DUPLICATE_RECORD') fail(event, 409, code, 'Kode batch sudah digunakan.')
    if (code === 'BUSINESS_RULE_VIOLATION') fail(event, 422, code, 'Fasilitas, tanggal, atau daftar peralatan tidak memenuhi aturan.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Distribusi tidak dapat disimpan saat ini.')
  }

  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object' || !('id' in row)) {
    try { await releaseIdempotency(event, claim, false, 'DISTRIBUTION_CREATE_OUTCOME_UNKNOWN') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Hasil pembuatan batch belum dapat dipastikan. Periksa daftar distribusi sebelum mencoba kembali.')
  }

  const responseBody = { success: true, data: row, meta: meta(event) }
  try {
    await completeIdempotency(event, claim, 201, responseBody)
  } catch {
    try { await releaseIdempotency(event, claim, false, 'DISTRIBUTION_CREATE_REPLAY_PERSIST_FAILED') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Batch telah dibuat, tetapi status replay belum tersimpan. Periksa daftar distribusi sebelum mencoba kembali.')
  }
  setResponseStatus(event, 201)
  setHeader(event, 'Location', '/api/v1/distributions/' + String((row as { id: string }).id))
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return responseBody
})
