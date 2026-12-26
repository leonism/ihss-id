import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requirePermission(identity,'ticket.read')
 const id=getRouterParam(event,'id')||'';if(!UUID.test(id))fail(event,400,'VALIDATION_ERROR','ID tiket tidak valid.')
 const supabase=createSupabaseServerClient(event)
 const {data:ticket,error}=await supabase.from('fault_tickets').select('*').eq('id',id).maybeSingle()
 if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Detail tiket tidak dapat dimuat.')
 if(!ticket)fail(event,404,'NOT_FOUND','Tiket tidak ditemukan atau berada di luar cakupan Anda.')
 const [equipment,facility,downtime]=await Promise.all([
  supabase.from('equipment').select('id,serial_number,product_name,status,facility_id').eq('id',ticket.equipment_id).maybeSingle(),
  supabase.from('facilities').select('id,name,facility_code,address').eq('id',ticket.facility_id).maybeSingle(),
  supabase.from('downtime_records').select('id,record_code,status,trigger_type,resolve_date,resolved_hours,created_at') .eq('equipment_id',ticket.equipment_id).order('created_at',{ascending:false}),
 ])
 if(equipment.error||facility.error||downtime.error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Ringkasan tiket tidak dapat dimuat.')
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return ok(event,{...ticket,equipment:equipment.data,facility:facility.data,downtime:downtime.data||[]})
})
