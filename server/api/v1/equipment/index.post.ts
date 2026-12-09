import { claimIdempotency, completeIdempotency, releaseIdempotency } from '../../../utils/idempotency'
import type { IdempotencyClaim } from '../../../utils/idempotency'
import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requireCsrf } from '../../../utils/auth-contract'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { EquipmentValidationError, parseEquipmentCreate } from '../../../utils/equipment'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'equipment.create')
  requireCsrf(event)

  const rawBody = await readBody(event).catch(() => null)
  let payload
  try {
    payload = parseEquipmentCreate(rawBody)
  } catch (error) {
    if (error instanceof EquipmentValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data peralatan tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  const key = getHeader(event, 'idempotency-key')
  if (!key) fail(event, 400, 'VALIDATION_ERROR', 'Header Idempotency-Key wajib diisi.', [
    { field: 'Idempotency-Key', code: 'REQUIRED', message: 'Setiap pembuatan peralatan memerlukan kunci idempotensi.' },
  ])

  let decision: Awaited<ReturnType<typeof claimIdempotency>>
  try {
    decision = await claimIdempotency(event, identity, 'equipment.create.v1', key, payload)
  } catch (error) {
    if (error instanceof TypeError) fail(event, 400, 'VALIDATION_ERROR', 'Header Idempotency-Key tidak valid.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan pembuatan peralatan belum tersedia.')
  }

  if (decision.status === 'REPLAY') {
    setResponseStatus(event, decision.responseStatus)
    const body = decision.responseBody && typeof decision.responseBody === 'object' && !Array.isArray(decision.responseBody)
      ? decision.responseBody as Record<string, unknown>
      : {}
    const data = body.data && typeof body.data === 'object' ? body.data as Record<string, unknown> : {}
    if (typeof data.id === 'string') setHeader(event, 'Location', '/api/v1/equipment/' + data.id)
    setHeader(event, 'Cache-Control', 'no-store')
    return body
  }
  if (decision.status === 'CONFLICT') fail(event, 409, 'CONFLICT', 'Idempotency-Key sudah digunakan untuk data permintaan yang berbeda.')
  if (decision.status === 'IN_PROGRESS') {
    setHeader(event, 'Retry-After', decision.retryAfterSeconds)
    fail(event, 409, 'IN_PROGRESS', 'Pembuatan peralatan masih diproses.')
  }
  if (decision.status === 'RECONCILIATION_REQUIRED') {
    fail(event, 409, 'RECONCILIATION_REQUIRED', 'Permintaan sebelumnya memerlukan rekonsiliasi. Jangan membuat ulang peralatan.')
  }

  const claim: IdempotencyClaim = decision
  let inserted: unknown = null
  let insertError: { code?: string } | null = null
  try {
    const result = await createSupabaseServerClient(event).from('equipment')
      .insert({ ...payload, status: 'PENDING_DELIVERY' })
      .select('id, product_code, serial_number, product_name, category_id, facility_id, status, manufacturer, manufacture_date, warranty_expiry, aspak_registered, last_maintenance_at, created_at, updated_at')
      .single()
    inserted = result.data
    insertError = result.error
  } catch {
    try { await releaseIdempotency(event, claim, false, 'EQUIPMENT_CREATE_OUTCOME_UNKNOWN') } catch { /* retain the claim lease */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Hasil pembuatan peralatan belum dapat dipastikan. Periksa data dan rekonsiliasi sebelum mencoba lagi.')
  }

  if (insertError) {
    try { await releaseIdempotency(event, claim, true, 'EQUIPMENT_CREATE_REJECTED') } catch { /* database constraint remains authoritative */ }
    if (insertError.code === '23505') fail(event, 409, 'DUPLICATE_RECORD', 'Nomor seri peralatan sudah terdaftar.')
    if (insertError.code === '23503' || insertError.code === '23514') fail(event, 422, 'BUSINESS_RULE_VIOLATION', 'Kategori atau fasilitas tidak valid.')
    if (insertError.code === '42501') fail(event, 403, 'FORBIDDEN', 'Pembuatan peralatan tidak diizinkan.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Peralatan tidak dapat disimpan saat ini.')
  }

  if (!inserted || typeof inserted !== 'object' || !('id' in inserted)) {
    try { await releaseIdempotency(event, claim, false, 'EQUIPMENT_CREATE_RESPONSE_UNKNOWN') } catch { /* retain the claim lease */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Pembuatan peralatan belum dapat dipastikan. Periksa rekonsiliasi sebelum mencoba lagi.')
  }

  const responseBody = { success: true, data: inserted, meta: meta(event) }
  try {
    await completeIdempotency(event, claim, 201, responseBody)
  } catch {
    try { await releaseIdempotency(event, claim, false, 'EQUIPMENT_CREATE_REPLAY_PERSIST_FAILED') } catch { /* retain the claim lease */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Peralatan telah dibuat, tetapi status replay belum dapat disimpan. Periksa daftar peralatan sebelum mencoba lagi.')
  }

  setResponseStatus(event, 201)
  setHeader(event, 'Location', '/api/v1/equipment/' + String((inserted as { id: string }).id))
  setHeader(event, 'Cache-Control', 'no-store')
  return responseBody
})
