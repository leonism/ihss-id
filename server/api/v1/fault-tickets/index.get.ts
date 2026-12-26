import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const STATUSES = ['PENDING','ON_PROGRESS','SELESAI']
const FAULT_TYPES = ['HARDWARE','SOFTWARE','POWER_BATTERY','OTHER']

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity,'ticket.read')
  const q = getQuery(event) as Record<string,unknown>
  const allowed = new Set(['page','page_size','facility_id','equipment_id','status','fault_type','assigned_to','sla_breached','q','sort'])
  for (const [key,value] of Object.entries(q)) {
    if (!allowed.has(key) || typeof value!=='string') fail(event,400,'VALIDATION_ERROR','Filter tiket tidak valid.',[{field:key,code:'INVALID_VALUE'}])
  }
  const page = Number(q.page||1), pageSize = Number(q.page_size||25)
  if (!Number.isInteger(page)||page<1||page>1000000||!Number.isInteger(pageSize)||pageSize<1||pageSize>100) fail(event,400,'VALIDATION_ERROR','Pagination tidak valid.')
  for (const key of ['facility_id','equipment_id','assigned_to']) {
    const value=q[key] as string|undefined
    if (value&&!UUID.test(value)) fail(event,400,'VALIDATION_ERROR','ID filter tidak valid.',[{field:key,code:'INVALID_UUID'}])
  }
  if (q.status&&!STATUSES.includes(q.status as string)) fail(event,400,'VALIDATION_ERROR','Status tiket tidak valid.')
  if (q.fault_type&&!FAULT_TYPES.includes(q.fault_type as string)) fail(event,400,'VALIDATION_ERROR','Jenis gangguan tidak valid.')
  if (q.sla_breached&&q.sla_breached!=='true'&&q.sla_breached!=='false') fail(event,400,'VALIDATION_ERROR','Filter SLA tidak valid.')
  const search=String(q.q||'').trim()
  if(search.length>100|| (search&&!/^[\p{L}\p{N} .#_/-]+$/u.test(search))) fail(event,400,'VALIDATION_ERROR','Kata pencarian tidak valid.')
  const sort=String(q.sort||'-created_at')
  const sortField=sort.startsWith('-')?sort.slice(1):sort
  if(!['created_at','sla_deadline'].includes(sortField)) fail(event,400,'VALIDATION_ERROR','Pengurutan tidak valid.')
  let request=createSupabaseServerClient(event).from('fault_tickets')
    .select('id,ticket_number,equipment_id,facility_id,reported_by,fault_type,description,admin_name,admin_phone,status,follow_up_action,follow_up_note,assigned_to,sla_deadline,responded_at,resolved_at,evidence_object_path,ba_penyelesaian_object_path,created_at,updated_at',{count:'exact'})
    .order(sortField,{ascending:!sort.startsWith('-'),nullsFirst:false}).order('id',{ascending:true})
    .range((page-1)*pageSize,page*pageSize-1)
  if(q.facility_id) request=request.eq('facility_id',q.facility_id)
  if(q.equipment_id) request=request.eq('equipment_id',q.equipment_id)
  if(q.status) request=request.eq('status',q.status)
  if(q.fault_type) request=request.eq('fault_type',q.fault_type)
  if(q.assigned_to) request=request.eq('assigned_to',q.assigned_to)
  if(q.sla_breached==='true') request=request.eq('status','PENDING').lt('sla_deadline',new Date().toISOString())
  if(q.sla_breached==='false') request=request.or('status.neq.PENDING,sla_deadline.gte.'+new Date().toISOString())
  if(search) request=request.ilike('ticket_number','%'+search+'%')
  const {data,error,count}=await request
  if(error) fail(event,503,'DEPENDENCY_UNAVAILABLE','Daftar tiket tidak dapat dimuat.')
  const total=count??0
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  return {success:true,data:data||[],meta:{...meta(event),pagination:{page,page_size:pageSize,total,total_pages:total?Math.ceil(total/pageSize):0}}}
})
