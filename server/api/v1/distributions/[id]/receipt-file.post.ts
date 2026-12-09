import { claimIdempotency, completeIdempotency, releaseIdempotency } from '../../../../utils/idempotency'
import type { IdempotencyClaim, IdempotencyDecision } from '../../../../utils/idempotency'
import { fail, meta, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'
import { isDistributionUuid } from '../../../../utils/distributions'

const MAX_BYTES = 5 * 1024 * 1024
const BUCKET = 'distribution-receipts'

function safeFilename(value: string): string | null {
  const name = value.trim()
  if (!name || name.length > 120 || name.startsWith('.') || name.includes('..')
    || !/^[A-Za-z0-9][A-Za-z0-9._ -]{0,119}$/.test(name)) return null
  return name
}

function matchesSignature(bytes: Uint8Array, mime: string): boolean {
  if (mime === 'application/pdf') {
    return bytes.length >= 5 && String.fromCharCode(...bytes.slice(0, 5)) === '%PDF-'
  }
  if (mime === 'image/jpeg') return bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff
  if (mime === 'image/png') {
    return bytes.length >= 8 && [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a].every((value, index) => bytes[index] === value)
  }
  return false
}

function checksum(bytes: Uint8Array): Promise<string> {
  const input = new ArrayBuffer(bytes.byteLength)
  new Uint8Array(input).set(bytes)
  return crypto.subtle.digest('SHA-256', input).then((digest) =>
    Array.from(new Uint8Array(digest), value => value.toString(16).padStart(2, '0')).join(''),
  )
}

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'distribution.receipt.confirm')
  requireCsrf(event)
  const id = getRouterParam(event, 'id') || ''
  if (!isDistributionUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID distribusi tidak valid.')

  const parts = await readMultipartFormData(event)
  const files = (parts || []).filter(part => part.name === 'file' && part.filename)
  if (files.length !== 1 || (parts || []).length !== 1) {
    fail(event, 400, 'VALIDATION_ERROR', 'Unggah tepat satu berkas tanda terima.')
  }
  const file = files[0]!
  const filename = safeFilename(file.filename || '')
  const mime = String(file.type || '').toLowerCase()
  const bytes = new Uint8Array(file.data)
  if (!filename) fail(event, 400, 'VALIDATION_ERROR', 'Nama berkas tidak valid.')
  if (!['application/pdf', 'image/jpeg', 'image/png'].includes(mime)) {
    fail(event, 415, 'UNSUPPORTED_MEDIA_TYPE', 'Format tanda terima harus PDF, JPEG, atau PNG.')
  }
  if (bytes.byteLength === 0) fail(event, 400, 'VALIDATION_ERROR', 'Berkas tanda terima kosong.')
  if (bytes.byteLength > MAX_BYTES) fail(event, 413, 'PAYLOAD_TOO_LARGE', 'Ukuran tanda terima maksimum 5 MiB.')
  const expectedExtension = mime === 'application/pdf' ? /\.pdf$/i : mime === 'image/jpeg' ? /\.(jpe?g)$/i : /\.png$/i
  if (!expectedExtension.test(filename) || !matchesSignature(bytes, mime)) {
    fail(event, 415, 'UNSUPPORTED_MEDIA_TYPE', 'Ekstensi, tipe, dan isi berkas tidak cocok.')
  }
  const sha256 = await checksum(bytes)
  const supabase = createSupabaseServerClient(event)
  const { data: distribution, error: distributionError } = await supabase.from('distributions')
    .select('id, status')
    .eq('id', id)
    .maybeSingle()
  if (distributionError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Distribusi tidak dapat diverifikasi.')
  if (!distribution) fail(event, 404, 'NOT_FOUND', 'Distribusi tidak ditemukan atau berada di luar cakupan Anda.')
  if (distribution.status !== 'ON_DELIVERY') fail(event, 409, 'INVALID_TRANSITION', 'Bukti hanya dapat diunggah untuk distribusi ON_DELIVERY.')

  const key = getHeader(event, 'idempotency-key')
  if (!key) fail(event, 400, 'VALIDATION_ERROR', 'Header Idempotency-Key wajib diisi.')
  let decision: IdempotencyDecision
  try {
    decision = await claimIdempotency(event, identity, 'distributions.receipt.file.v1', key, {
      distribution_id: id, file_name: filename, mime_type: mime, size_bytes: bytes.byteLength, checksum_sha256: sha256,
    })
  } catch (error) {
    if (error instanceof TypeError) fail(event, 400, 'VALIDATION_ERROR', 'Idempotency-Key tidak valid.')
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan idempotensi unggahan tidak tersedia.')
  }
  if (decision.status === 'REPLAY') {
    setResponseStatus(event, decision.responseStatus)
    setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
    return decision.responseBody
  }
  if (decision.status === 'CONFLICT') fail(event, 409, 'CONFLICT', 'Idempotency-Key digunakan untuk berkas yang berbeda.')
  if (decision.status === 'IN_PROGRESS') {
    setHeader(event, 'Retry-After', decision.retryAfterSeconds)
    fail(event, 409, 'IN_PROGRESS', 'Unggahan tanda terima masih diproses.')
  }
  if (decision.status === 'RECONCILIATION_REQUIRED') {
    fail(event, 409, 'RECONCILIATION_REQUIRED', 'Unggahan sebelumnya memerlukan rekonsiliasi. Periksa bukti distribusi sebelum mengunggah ulang.')
  }

  const claim = decision as IdempotencyClaim
  const objectPath = 'DISTRIBUTION/' + id + '/' + crypto.randomUUID() + '-' + filename
  const { data: signed, error: signError } = await supabase.storage.from(BUCKET).createSignedUploadUrl(objectPath, { upsert: false })
  if (signError || !signed?.token) {
    try { await releaseIdempotency(event, claim, true, 'DISTRIBUTION_UPLOAD_INTENT_REJECTED') } catch { /* retain claim */ }
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan penyimpanan tanda terima tidak tersedia.')
  }

  const bodyFile = new Blob([bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength)], { type: mime })
  const { error: uploadError } = await supabase.storage.from(BUCKET)
    .uploadToSignedUrl(objectPath, signed.token, bodyFile, { contentType: mime })
  if (uploadError) {
    try { await releaseIdempotency(event, claim, false, 'DISTRIBUTION_UPLOAD_OUTCOME_UNKNOWN') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Hasil unggahan belum dapat dipastikan. Jangan unggah ulang dengan kunci baru sebelum memeriksa bukti.')
  }

  const { data: attachment, error: registerError } = await supabase.from('file_attachments')
    .insert({
      uploaded_by: identity.id,
      bucket: BUCKET,
      object_path: objectPath,
      file_name: filename,
      mime_type: mime,
      size_bytes: bytes.byteLength,
      entity_type: 'DISTRIBUTION',
      entity_id: id,
      checksum_sha256: sha256,
    })
    .select('id, bucket, object_path, file_name, mime_type, size_bytes, entity_type, entity_id, checksum_sha256, created_at')
    .single()
  if (registerError || !attachment) {
    try { await releaseIdempotency(event, claim, false, 'DISTRIBUTION_FILE_REGISTRATION_UNKNOWN') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Berkas telah diunggah, tetapi metadata belum dapat dipastikan. Periksa rekonsiliasi sebelum mencoba kembali.')
  }

  const responseBody = { success: true, data: attachment, meta: meta(event) }
  try {
    await completeIdempotency(event, claim, 201, responseBody)
  } catch {
    try { await releaseIdempotency(event, claim, false, 'DISTRIBUTION_FILE_REPLAY_PERSIST_FAILED') } catch { /* retain claim */ }
    fail(event, 503, 'RECONCILIATION_REQUIRED', 'Berkas telah diregistrasi, tetapi status replay belum tersimpan. Periksa dokumen sebelum mencoba kembali.')
  }
  setResponseStatus(event, 201)
  setHeader(event, 'Location', '/api/v1/files/' + attachment.id)
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return responseBody
})
