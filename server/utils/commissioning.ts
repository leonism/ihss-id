import type { H3Event } from 'h3'
import type { AppIdentity } from './identity'
import { claimIdempotency, completeIdempotency, releaseIdempotency } from './idempotency'
import type { IdempotencyClaim, IdempotencyDecision } from './idempotency'
import { fail, meta } from './auth-contract'
import type { ApiMeta } from './auth-contract'
import { createSupabaseServerClient } from './supabase'

export function requireCommissioningUuid(value: unknown): string {
  if (typeof value !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
    throw createError({ statusCode: 400, statusMessage: 'VALIDATION_ERROR', data: { code: 'VALIDATION_ERROR' } })
  }
  return value
}

export type CommissioningResponse = { success: true; data: unknown; meta: ApiMeta }

export async function commissioningRpc(
  event: H3Event, identity: AppIdentity, operation: string, payload: Record<string, unknown>,
  rpcName: string, rpcArgs: Record<string, unknown>, statusCode = 200,
): Promise<CommissioningResponse> {
  const key = getHeader(event, 'idempotency-key')
  if (!key) fail(event, 400, 'VALIDATION_ERROR', 'Header Idempotency-Key wajib diisi.')
  let decision: IdempotencyDecision
  try {
    decision = await claimIdempotency(event, identity, operation, key, payload)
  } catch (error) {
    if (error instanceof TypeError) fail(event, 400, 'VALIDATION_ERROR', 'Idempotency-Key tidak valid.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan idempotensi tidak tersedia.')
  }
  if (decision.status === 'REPLAY') {
    setResponseStatus(event, decision.responseStatus)
    setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
    const replay = decision.responseBody
    if (!replay || typeof replay !== 'object' || Array.isArray(replay) || !('data' in replay)) {
      fail(event, 503, 'RECONCILIATION_REQUIRED', 'Respons replay tidak valid. Periksa data sebelum mencoba kembali.')
    }
    return replay as unknown as CommissioningResponse
  }
  if (decision.status === 'CONFLICT') fail(event, 409, 'CONFLICT', 'Idempotency-Key digunakan untuk permintaan berbeda.')
  if (decision.status === 'IN_PROGRESS') {
    setHeader(event, 'Retry-After', decision.retryAfterSeconds)
    fail(event, 409, 'IN_PROGRESS', 'Permintaan masih diproses.')
  }
  if (decision.status === 'RECONCILIATION_REQUIRED') fail(event, 409, 'RECONCILIATION_REQUIRED', 'Permintaan sebelumnya memerlukan rekonsiliasi.')
  const claim = decision as IdempotencyClaim
  const { data, error } = await createSupabaseServerClient(event).rpc(rpcName, rpcArgs)
  if (error) {
    try { await releaseIdempotency(event, claim, true, 'COMMISSIONING_COMMAND_REJECTED') } catch { /* keep claim for reconciliation */ }
    const code = String((error as any).code || '')
    if (code === '42501') fail(event, 403, 'FORBIDDEN', 'Operasi commissioning tidak diizinkan.')
    if (code === '22023') fail(event, 400, 'VALIDATION_ERROR', 'Data commissioning tidak valid.')
    if (code === '40001') fail(event, 409, 'CONFLICT', 'Data berubah. Muat ulang sebelum mencoba kembali.')
    if (code === '23505') fail(event, 409, 'DUPLICATE_RECORD', 'Kode referensi sudah digunakan.')
    if (code === '23514' || code === '23503' || code === 'P0002') fail(event, 422, 'BUSINESS_RULE_VIOLATION', 'Persyaratan commissioning belum terpenuhi.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Operasi commissioning tidak dapat diselesaikan.')
  }
  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object') {
    try { await releaseIdempotency(event, claim, false, 'COMMISSIONING_OUTCOME_UNKNOWN') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Hasil operasi belum dapat dipastikan. Periksa data sebelum mencoba kembali.')
  }
  const body = { success: true, data: row, meta: meta(event) }
  try { await completeIdempotency(event, claim, statusCode, body) } catch {
    try { await releaseIdempotency(event, claim, false, 'COMMISSIONING_REPLAY_PERSIST_FAILED') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Operasi tersimpan, tetapi status replay belum tersimpan. Periksa data sebelum mencoba kembali.')
  }
  setResponseStatus(event, statusCode)
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return body
}
