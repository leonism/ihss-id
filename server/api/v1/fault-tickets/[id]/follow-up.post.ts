import { fail, meta, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { commissioningRpc } from '../../../../utils/commissioning'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const ACTIONS=['SERVICE','RETURN','DISKUSI']
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requirePermission(identity,'ticket.progress');requireCsrf(event)
 const id=getRouterParam(event,'id')||'';if(!UUID.test(id))fail(event,400,'VALIDATION_ERROR','ID tiket tidak valid.')
 const body=await readBody(event).catch(()=>null)
 if(!body||typeof body!=='object'||Array.isArray(body)||Object.keys(body).some(k=>!['follow_up_action','follow_up_note','assigned_to'].includes(k))
   ||typeof body.follow_up_action!=='string'||!ACTIONS.includes(body.follow_up_action)
   ||(body.follow_up_note!==undefined&&body.follow_up_note!==null&&(typeof body.follow_up_note!=='string'||body.follow_up_note.length>2000))
   ||(body.assigned_to!==undefined&&body.assigned_to!==null&&(typeof body.assigned_to!=='string'||!UUID.test(body.assigned_to))))fail(event,400,'VALIDATION_ERROR','Tindak lanjut tiket tidak valid.')
 const key=getHeader(event,'idempotency-key');if(!key)fail(event,400,'VALIDATION_ERROR','Header Idempotency-Key wajib diisi.')
 const payload={ticket_id:id,follow_up_action:body.follow_up_action,follow_up_note:body.follow_up_note||null,assigned_to:body.assigned_to||null}
 const response=await commissioningRpc(event,identity,'fault-tickets.progress.v1',key,payload,'progress_fault_ticket',{
  p_ticket_id:id,p_follow_up_action:payload.follow_up_action,p_follow_up_note:payload.follow_up_note,p_assigned_to:payload.assigned_to,
 })
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return {success:true,data:response.data,meta:meta(event)}
})
