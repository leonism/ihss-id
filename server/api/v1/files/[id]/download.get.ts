import { fail, ok } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event)
 const id=getRouterParam(event,'id')||'';if(!UUID.test(id))fail(event,400,'VALIDATION_ERROR','ID file tidak valid.')
 const supabase=createSupabaseServerClient(event)
 const {data:file,error}=await supabase.from('file_attachments').select('id,entity_type,entity_id,bucket,object_path,file_name,mime_type,size_bytes').eq('id',id).maybeSingle()
 if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Metadata file tidak dapat dimuat.')
 if(!file)fail(event,404,'NOT_FOUND','File tidak ditemukan atau berada di luar cakupan Anda.')
 if(file.entity_type==='TICKET')requirePermission(identity,'ticket.read')
 else if(file.entity_type==='PM')requirePermission(identity,'pm.read')
 else fail(event,404,'NOT_FOUND','File tidak ditemukan.')
 const {data,error:signError}=await supabase.storage.from(file.bucket).createSignedUrl(file.object_path,300,{download:file.file_name})
 if(signError||!data?.signedUrl)fail(event,503,'DEPENDENCY_UNAVAILABLE','Tautan unduhan tidak dapat dibuat.')
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return ok(event,{download_url:data.signedUrl,expires_in_seconds:300,file_name:file.file_name,mime_type:file.mime_type,size_bytes:file.size_bytes})
})
