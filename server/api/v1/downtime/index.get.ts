import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const DATE=/^\d{4}-\d{2}-\d{2}$/
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requirePermission(identity,'downtime.read')
 const q=getQuery(event) as Record<string,unknown>
 const allowed=new Set(['page','page_size','facility_id','equipment_id','status','from','to'])
 for(const [key,value] of Object.entries(q))if(!allowed.has(key)||typeof value!=='string')fail(event,400,'VALIDATION_ERROR','Filter downtime tidak valid.',[{field:key,code:'INVALID_VALUE'}])
 const page=Number(q.page||1),pageSize=Number(q.page_size||25)
 if(!Number.isInteger(page)||page<1||page>1000000||!Number.isInteger(pageSize)||pageSize<1||pageSize>100)fail(event,400,'VALIDATION_ERROR','Pagination tidak valid.')
 for(const key of ['facility_id','equipment_id'])if(q[key]&&!UUID.test(q[key] as string))fail(event,400,'VALIDATION_ERROR','ID filter tidak valid.')
 if(q.status&&!['ON_PROGRESS','RESOLVED'].includes(q.status as string))fail(event,400,'VALIDATION_ERROR','Status downtime tidak valid.')
 for(const key of ['from','to'])if(q[key]&&!DATE.test(q[key] as string))fail(event,400,'VALIDATION_ERROR','Tanggal filter tidak valid.')
 if(q.from&&q.to&&(q.from as string)>(q.to as string))fail(event,400,'VALIDATION_ERROR','Rentang tanggal tidak valid.')
 let request=createSupabaseServerClient(event).from('downtime_records')
  .select('id,record_code,equipment_id,facility_id,ticket_id,status,problem_type,follow_up_action,follow_up_note,trigger_type,resolve_date,resolved_hours,created_at,updated_at',{count:'exact'})
  .order('created_at',{ascending:false}).order('id',{ascending:true}).range((page-1)*pageSize,page*pageSize-1)
 if(q.facility_id)request=request.eq('facility_id',q.facility_id)
 if(q.equipment_id)request=request.eq('equipment_id',q.equipment_id)
 if(q.status)request=request.eq('status',q.status)
 if(q.from)request=request.gte('created_at',q.from+'T00:00:00.000Z')
 if(q.to)request=request.lt('created_at',(new Date(new Date(q.to as string+'T00:00:00.000Z').getTime()+86400000)).toISOString())
 const {data,error,count}=await request
 if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Daftar downtime tidak dapat dimuat.')
 const total=count??0
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return {success:true,data:data||[],meta:{...meta(event),pagination:{page,page_size:pageSize,total,total_pages:total?Math.ceil(total/pageSize):0}}}
})
