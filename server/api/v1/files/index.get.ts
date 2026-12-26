import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event)
 const q=getQuery(event)
 if(Object.keys(q).some(k=>!['entity_type','entity_id'].includes(k))||typeof q.entity_type!=='string'||typeof q.entity_id!=='string'||!UUID.test(q.entity_id))fail(event,400,'VALIDATION_ERROR','Filter file tidak valid.')
 if(q.entity_type==='TICKET')requirePermission(identity,'ticket.read')
 else if(q.entity_type==='PM')requirePermission(identity,'pm.read')
 else fail(event,400,'VALIDATION_ERROR','Jenis entitas file tidak didukung.')
 const {data,error}=await createSupabaseServerClient(event).from('file_attachments')
  .select('id,entity_type,entity_id,bucket,object_path,file_name,mime_type,size_bytes,created_at')
  .eq('entity_type',q.entity_type).eq('entity_id',q.entity_id).order('created_at',{ascending:false})
 if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Daftar file tidak dapat dimuat.')
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return {success:true,data:data||[],meta:meta(event)}
})
