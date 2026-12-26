import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  const query = getQuery(event)
  const entityType = String(query.entity_type || '')
  const entityId = String(query.entity_id || '')
  const permission = entityType === 'UJI_FUNGSI' ? 'test.read'
    : entityType === 'TRAINING' ? 'training.read'
      : entityType === 'HANDOVER' ? 'handover.read' : null
  if (!permission || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(entityId)) {
    fail(event,400,'VALIDATION_ERROR','Jenis atau ID entitas dokumen tidak valid.')
  }
  requirePermission(identity,permission)
  const { data,error } = await createSupabaseServerClient(event).from('file_attachments')
    .select('id,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id,created_at')
    .eq('entity_type',entityType).eq('entity_id',entityId).order('created_at',{ascending:false})
  if(error) fail(event,503,'DEPENDENCY_UNAVAILABLE','Daftar dokumen tidak dapat dimuat.')
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  return ok(event,data||[])
})
