import { fail, ok } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  const id = getRouterParam(event,'id') || ''
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id)) {
    fail(event,400,'VALIDATION_ERROR','ID dokumen tidak valid.')
  }
  const supabase = createSupabaseServerClient(event)
  const { data: file, error } = await supabase.from('file_attachments')
    .select('id,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id')
    .eq('id',id).maybeSingle()
  if (error) fail(event,503,'DEPENDENCY_UNAVAILABLE','Metadata dokumen tidak dapat dimuat.')
  if (!file) fail(event,404,'NOT_FOUND','Dokumen tidak ditemukan atau berada di luar cakupan Anda.')
  const permission = file.entity_type === 'UJI_FUNGSI' ? 'test.read'
    : file.entity_type === 'TRAINING' ? 'training.read'
      : file.entity_type === 'HANDOVER' ? 'handover.read' : null
  if (!permission) fail(event,404,'NOT_FOUND','Dokumen tidak tersedia.')
  requirePermission(identity,permission)
  const expectedBucket = file.entity_type === 'UJI_FUNGSI' ? 'uji-fungsi-docs'
    : file.entity_type === 'TRAINING' ? 'training-docs' : 'handover-docs'
  if (file.bucket !== expectedBucket) fail(event,404,'NOT_FOUND','Dokumen tidak tersedia.')
  const { data: signed, error: signError } = await supabase.storage.from(expectedBucket)
    .createSignedUrl(file.object_path,300,{download:file.file_name})
  if (signError || !signed?.signedUrl) fail(event,503,'DEPENDENCY_UNAVAILABLE','Tautan dokumen tidak dapat dibuat.')
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  return ok(event,{download_url:signed.signedUrl,expires_in_seconds:300,file_name:file.file_name,mime_type:file.mime_type,size_bytes:file.size_bytes})
})
