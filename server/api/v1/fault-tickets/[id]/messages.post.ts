import { fail, meta, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'
import { commissioningRpc } from '../../../../utils/commissioning'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requirePermission(identity,'ticket.message');requireCsrf(event)
 const id=getRouterParam(event,'id')||'';if(!UUID.test(id))fail(event,400,'VALIDATION_ERROR','ID tiket tidak valid.')
 const body=await readBody(event).catch(()=>null)
 if(!body||typeof body!=='object'||Array.isArray(body)||Object.keys(body).some(k=>!['message','attachment_file_id'].includes(k))
   ||typeof body.message!=='string'||body.message.trim().length<1||body.message.trim().length>4000
   ||(body.attachment_file_id!==undefined&&body.attachment_file_id!==null&&(typeof body.attachment_file_id!=='string'||!UUID.test(body.attachment_file_id))))fail(event,400,'VALIDATION_ERROR','Pesan tiket tidak valid.')
 let attachmentPath:string|null=null
 if(body.attachment_file_id){
  const {data,error}=await createSupabaseServerClient(event).from('file_attachments').select('object_path,entity_type,entity_id,bucket,mime_type,size_bytes').eq('id',body.attachment_file_id).maybeSingle()
  if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Lampiran pesan tidak dapat dimuat.')
  if(!data||data.entity_type!=='TICKET'||data.entity_id!==id||data.bucket!=='evidence')fail(event,404,'NOT_FOUND','Lampiran tidak ditemukan atau berada di luar cakupan tiket.')
  attachmentPath=data.object_path
 }
 const key=getHeader(event,'idempotency-key');if(!key)fail(event,400,'VALIDATION_ERROR','Header Idempotency-Key wajib diisi.')
 const payload={ticket_id:id,message:body.message.trim(),attachment_file_id:body.attachment_file_id||null}
 const response=await commissioningRpc(event,identity,'fault-tickets.message.v1',key,payload,'post_ticket_message',{
  p_ticket_id:id,p_message:payload.message,p_attachment_object_path:attachmentPath,
 },201)
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return {success:true,data:response.data,meta:meta(event)}
})
