import { fail, meta, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'
import { commissioningRpc } from '../../../../utils/commissioning'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requirePermission(identity,'ticket.resolve');requireCsrf(event)
 const id=getRouterParam(event,'id')||'';if(!UUID.test(id))fail(event,400,'VALIDATION_ERROR','ID tiket tidak valid.')
 const body=await readBody(event).catch(()=>null)
 if(!body||typeof body!=='object'||Array.isArray(body)||Object.keys(body).some(k=>!['ba_penyelesaian_file_id','follow_up_note'].includes(k))
   ||typeof body.ba_penyelesaian_file_id!=='string'||!UUID.test(body.ba_penyelesaian_file_id)
   ||(body.follow_up_note!==undefined&&body.follow_up_note!==null&&(typeof body.follow_up_note!=='string'||body.follow_up_note.length>2000)))fail(event,400,'VALIDATION_ERROR','Data penyelesaian tiket tidak valid.')
 const {data:file,error:fileError}=await createSupabaseServerClient(event).from('file_attachments').select('object_path,entity_type,entity_id,bucket').eq('id',body.ba_penyelesaian_file_id).maybeSingle()
 if(fileError)fail(event,503,'DEPENDENCY_UNAVAILABLE','Dokumen penyelesaian tidak dapat dimuat.')
 if(!file||file.entity_type!=='TICKET'||file.entity_id!==id||file.bucket!=='service-reports')fail(event,404,'NOT_FOUND','Dokumen BA penyelesaian tidak ditemukan atau berada di luar cakupan tiket.')
 const key=getHeader(event,'idempotency-key');if(!key)fail(event,400,'VALIDATION_ERROR','Header Idempotency-Key wajib diisi.')
 const payload={ticket_id:id,ba_penyelesaian_file_id:body.ba_penyelesaian_file_id,follow_up_note:body.follow_up_note||null}
 const response=await commissioningRpc(event,identity,'fault-tickets.resolve.v1',key,payload,'resolve_fault_ticket',{
  p_ticket_id:id,p_ba_object_path:file.object_path,p_follow_up_note:payload.follow_up_note,
 })
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return {success:true,data:response.data,meta:meta(event)}
})
