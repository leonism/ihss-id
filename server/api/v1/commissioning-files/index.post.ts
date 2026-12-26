import { claimIdempotency, completeIdempotency, releaseIdempotency } from '../../../utils/idempotency'
import type { IdempotencyClaim, IdempotencyDecision } from '../../../utils/idempotency'
import { fail, meta, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const MAX_BYTES = 5 * 1024 * 1024
const TYPES = {
  UJI_FUNGSI: { bucket: 'uji-fungsi-docs', permission: 'test.record', table: 'functional_tests' },
  TRAINING: { bucket: 'training-docs', permission: 'training.record', table: 'trainings' },
  HANDOVER: { bucket: 'handover-docs', permission: 'handover.manage', table: 'handovers' },
} as const

function signatureMatches(bytes: Uint8Array, mime: string) {
  if (mime === 'application/pdf') return bytes.length >= 5 && String.fromCharCode(...bytes.slice(0, 5)) === '%PDF-'
  if (mime === 'image/jpeg') return bytes.length >= 3 && bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255
  if (mime === 'image/png') return bytes.length >= 8 && [137,80,78,71,13,10,26,10].every((v,i) => bytes[i] === v)
  return false
}
function safeName(value: string) {
  const name = value.trim()
  return name.length > 0 && name.length <= 120 && /^[A-Za-z0-9][A-Za-z0-9._ -]{0,119}$/.test(name) && !name.includes('..') ? name : null
}
async function sha256(bytes: Uint8Array) {
  const input = new ArrayBuffer(bytes.byteLength); new Uint8Array(input).set(bytes)
  const digest = await crypto.subtle.digest('SHA-256', input)
  return Array.from(new Uint8Array(digest), v => v.toString(16).padStart(2,'0')).join('')
}

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requireCsrf(event)
  const parts = await readMultipartFormData(event)
  const fields = new Map<string,string>()
  const files = (parts || []).filter(p => p.name === 'file' && p.filename)
  for (const part of parts || []) if (part.name && !part.filename && part.data) fields.set(part.name, new TextDecoder().decode(part.data))
  if (files.length !== 1 || (parts || []).length !== fields.size + 1) fail(event, 400, 'VALIDATION_ERROR', 'Unggah tepat satu berkas dan metadata yang diperlukan.')
  const entityType = fields.get('entity_type') || ''
  const documentType = fields.get('document_type') || ''
  const entityId = fields.get('entity_id') || ''
  const type = TYPES[entityType as keyof typeof TYPES]
  if (!type || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(entityId)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Jenis atau ID dokumen tidak valid.')
  }
  requirePermission(identity, type.permission)
  const expectedFields = entityType === 'HANDOVER' ? ['entity_type','entity_id','document_type'] : ['entity_type','entity_id']
  if (fields.size !== expectedFields.length || expectedFields.some(name => !fields.has(name))) {
    fail(event,400,'VALIDATION_ERROR','Metadata dokumen tidak lengkap atau berisi kolom yang tidak dikenal.')
  }
  if ((entityType === 'HANDOVER' && !['STTB','BASTO','BA_ASPAK'].includes(documentType))
    || (entityType !== 'HANDOVER' && documentType !== '')) fail(event,400,'VALIDATION_ERROR','Jenis dokumen serah terima tidak valid.')
  const file = files[0]!
  const filename = safeName(file.filename || '')
  const mime = String(file.type || '').toLowerCase()
  const bytes = new Uint8Array(file.data)
  const extensionOk = mime === 'application/pdf' ? /\.pdf$/i.test(filename || '')
    : mime === 'image/jpeg' ? /\.jpe?g$/i.test(filename || '')
      : mime === 'image/png' ? /\.png$/i.test(filename || '') : false
  if (!filename || !['application/pdf','image/jpeg','image/png'].includes(mime) || !extensionOk
    || bytes.byteLength < 1 || bytes.byteLength > MAX_BYTES || !signatureMatches(bytes,mime)) {
    fail(event, 415, 'UNSUPPORTED_MEDIA_TYPE', 'Dokumen harus PDF, JPEG, atau PNG valid dengan ukuran maksimum 5 MiB.')
  }
  const supabase = createSupabaseServerClient(event)
  const { data: entity, error: entityError } = await supabase.from(type.table).select('id').eq('id',entityId).maybeSingle()
  if (entityError) fail(event,503,'DEPENDENCY_UNAVAILABLE','Entitas dokumen tidak dapat diverifikasi.')
  if (!entity) fail(event,404,'NOT_FOUND','Entitas tidak ditemukan atau berada di luar cakupan Anda.')
  const uploadId = crypto.randomUUID()
  const storedFilename = entityType === 'HANDOVER' ? documentType + '__' + uploadId + '__' + filename : uploadId + '__' + filename
  const checksum = await sha256(bytes)
  const key = getHeader(event,'idempotency-key')
  if (!key) fail(event,400,'VALIDATION_ERROR','Header Idempotency-Key wajib diisi.')
  let decision: IdempotencyDecision
  try {
    decision = await claimIdempotency(event,identity,'commissioning.files.upload.v1',key,{
      entity_type:entityType,entity_id:entityId,document_type:documentType,file_name:storedFilename,mime_type:mime,size_bytes:bytes.byteLength,checksum_sha256:checksum,
    })
  } catch (error) {
    if (error instanceof TypeError) fail(event,400,'VALIDATION_ERROR','Idempotency-Key tidak valid.')
    fail(event,503,'DEPENDENCY_UNAVAILABLE','Layanan idempotensi unggahan tidak tersedia.')
  }
  if (decision.status === 'REPLAY') { setResponseStatus(event,decision.responseStatus); return decision.responseBody }
  if (decision.status === 'CONFLICT') fail(event,409,'CONFLICT','Idempotency-Key digunakan untuk berkas berbeda.')
  if (decision.status === 'IN_PROGRESS') { setHeader(event,'Retry-After',decision.retryAfterSeconds); fail(event,409,'IN_PROGRESS','Unggahan masih diproses.') }
  if (decision.status === 'RECONCILIATION_REQUIRED') fail(event,409,'RECONCILIATION_REQUIRED','Unggahan sebelumnya memerlukan rekonsiliasi.')
  const claim = decision as IdempotencyClaim
  const objectPath = entityType + '/' + entityId + '/' + uploadId + '-' + storedFilename
  const blob = new Blob([bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength)],{type:mime})
  const { error: uploadError } = await supabase.storage.from(type.bucket).upload(objectPath,blob,{contentType:mime,upsert:false})
  if (uploadError) {
    try { await releaseIdempotency(event,claim,false,'COMMISSIONING_FILE_UPLOAD_UNKNOWN') } catch { /* retain claim */ }
    fail(event,503,'RECONCILIATION_REQUIRED','Hasil unggahan belum dapat dipastikan. Periksa dokumen sebelum mencoba kembali.')
  }
  const { data: attachment, error: insertError } = await supabase.from('file_attachments').insert({
    uploaded_by:identity.id,bucket:type.bucket,object_path:objectPath,file_name:storedFilename,mime_type:mime,
    size_bytes:bytes.byteLength,entity_type:entityType,entity_id:entityId,checksum_sha256:checksum,
  }).select('id,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id,checksum_sha256,created_at').single()
  if (insertError || !attachment) {
    try { await releaseIdempotency(event,claim,false,'COMMISSIONING_FILE_REGISTRATION_UNKNOWN') } catch { /* retain claim */ }
    fail(event,503,'RECONCILIATION_REQUIRED','Berkas tersimpan, tetapi metadata belum dapat dipastikan.')
  }
  if (entityType === 'UJI_FUNGSI') {
    const { error } = await supabase.rpc('attach_functional_test_evidence',{p_test_id:entityId,p_object_path:objectPath})
    if (error) {
      try { await releaseIdempotency(event,claim,false,'FUNCTIONAL_TEST_EVIDENCE_LINK_UNKNOWN') } catch { /* retain claim */ }
      fail(event,503,'RECONCILIATION_REQUIRED','Dokumen tersimpan tetapi belum terhubung ke percobaan uji fungsi.')
    }
  }
  const body = { success:true,data:attachment,meta:meta(event) }
  try { await completeIdempotency(event,claim,201,body) } catch {
    try { await releaseIdempotency(event,claim,false,'COMMISSIONING_FILE_REPLAY_PERSIST_FAILED') } catch { /* retain claim */ }
    fail(event,503,'RECONCILIATION_REQUIRED','Dokumen tersimpan tetapi status replay belum tersimpan.')
  }
  setResponseStatus(event,201)
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  return body
})
