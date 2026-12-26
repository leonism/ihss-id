import { fail, requireCsrf, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { commissioningRpc } from '../../../utils/commissioning'

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const FAULT_TYPES = ['HARDWARE','SOFTWARE','POWER_BATTERY','OTHER']

export default defineEventHandler(async (event) => {
  const identity=await requireIdentity(event)
  requirePermission(identity,'ticket.create')
  requireCsrf(event)
  const body=await readBody(event).catch(()=>null)
  const allowed=['equipment_id','facility_id','fault_type','description','admin_name','admin_phone']
  if(!body||typeof body!=='object'||Array.isArray(body)||Object.keys(body).some(k=>!allowed.includes(k))
    ||Object.keys(body).length!==allowed.length) fail(event,400,'VALIDATION_ERROR','Data tiket tidak valid.')
  if(typeof body.equipment_id!=='string'||!UUID.test(body.equipment_id)
    ||typeof body.facility_id!=='string'||!UUID.test(body.facility_id)
    ||typeof body.fault_type!=='string'||!FAULT_TYPES.includes(body.fault_type)
    ||typeof body.description!=='string'||body.description.trim().length<10||body.description.trim().length>2000
    ||typeof body.admin_name!=='string'||body.admin_name.trim().length<1||body.admin_name.trim().length>200
    ||typeof body.admin_phone!=='string'||body.admin_phone.replace(/\D/g,'').length<8||body.admin_phone.replace(/\D/g,'').length>20) {
    fail(event,400,'VALIDATION_ERROR','Data tiket tidak valid.')
  }
  const key=getHeader(event,'idempotency-key')
  if(!key) fail(event,400,'VALIDATION_ERROR','Header Idempotency-Key wajib diisi.')
  const payload={equipment_id:body.equipment_id,facility_id:body.facility_id,fault_type:body.fault_type,description:body.description.trim(),admin_name:body.admin_name.trim(),admin_phone:body.admin_phone}
  const response=await commissioningRpc(event,identity,'fault-tickets.create.v1',key,payload,'create_fault_ticket',{
    p_equipment_id:payload.equipment_id,p_facility_id:payload.facility_id,p_fault_type:payload.fault_type,
    p_description:payload.description,p_admin_name:payload.admin_name,p_admin_phone:payload.admin_phone,
  },201)
  const row=response.data as {id?:string}
  if(row?.id) setHeader(event,'Location','/api/v1/fault-tickets/'+row.id)
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  return {success:true,data:response.data,meta:meta(event)}
})
