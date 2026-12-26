import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requirePermission(identity,'downtime.read')
 const id=getRouterParam(event,'id')||'';if(!UUID.test(id))fail(event,400,'VALIDATION_ERROR','ID downtime tidak valid.')
 const supabase=createSupabaseServerClient(event)
 const {data:row,error}=await supabase.from('downtime_records').select('*').eq('id',id).maybeSingle()
 if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Detail downtime tidak dapat dimuat.')
 if(!row)fail(event,404,'NOT_FOUND','Downtime tidak ditemukan atau berada di luar cakupan Anda.')
 const {data:equipment,error:equipmentError}=await supabase.from('equipment').select('id,serial_number,product_name,status,facility_id').eq('id',row.equipment_id).maybeSingle()
 if(equipmentError)fail(event,503,'DEPENDENCY_UNAVAILABLE','Ringkasan peralatan tidak dapat dimuat.')
 let ticket=null
 if(row.ticket_id){
  const {data,error:ticketError}=await supabase.from('fault_tickets').select('id,ticket_number,status,fault_type,description,sla_deadline,assigned_to').eq('id',row.ticket_id).maybeSingle()
  if(ticketError)fail(event,503,'DEPENDENCY_UNAVAILABLE','Ringkasan tiket tidak dapat dimuat.')
  ticket=data
 }
 setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return ok(event,{...row,equipment,ticket})
})
