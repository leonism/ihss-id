import { fail, meta } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requirePermission(identity,'ticket.read')
 const id=getRouterParam(event,'id')||'';if(!UUID.test(id))fail(event,400,'VALIDATION_ERROR','ID tiket tidak valid.')
 const q=getQuery(event);const page=Number(q.page||1),pageSize=Number(q.page_size||50)
 if(Object.keys(q).some(k=>!['page','page_size'].includes(k))||!Number.isInteger(page)||page<1||!Number.isInteger(pageSize)||pageSize<1||pageSize>100)fail(event,400,'VALIDATION_ERROR','Pagination pesan tidak valid.')
 const supabase=createSupabaseServerClient(event)
 const {data,error,count}=await supabase.from('ticket_messages').select('id,ticket_id,sender_id,message,attachment_object_path,created_at',{count:'exact'}).eq('ticket_id',id).order('created_at',{ascending:true}).order('id',{ascending:true}).range((page-1)*pageSize,page*pageSize-1)
 if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Pesan tiket tidak dapat dimuat.')
 const {data:files,error:fileError}=await supabase.from('file_attachments').select('id,object_path,file_name,mime_type,size_bytes').eq('entity_type','TICKET').eq('entity_id',id)
 if(fileError)fail(event,503,'DEPENDENCY_UNAVAILABLE','Lampiran tiket tidak dapat dimuat.')
 const items=(data||[]).map(row=>({...row,attachment_file:(files||[]).find(f=>f.object_path===row.attachment_object_path)||null}))
 const total=count??0
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return {success:true,data:items,meta:{...meta(event),pagination:{page,page_size:pageSize,total,total_pages:total?Math.ceil(total/pageSize):0}}}
})
