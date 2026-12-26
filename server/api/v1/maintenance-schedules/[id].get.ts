import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { isMaintenanceUuid } from '../../../utils/maintenance'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity,'pm.read')
  const id=getRouterParam(event,'id')||''
  if(!isMaintenanceUuid(id)) fail(event,400,'VALIDATION_ERROR','ID jadwal PM tidak valid.')

  const supabase=createSupabaseServerClient(event)
  const {data:schedule,error}=await supabase.from('maintenance_schedules')
    .select('id,equipment_id,facility_id,maintenance_type,counter,due_date,status,actual_date,completed_by,notes,checklist,created_at,updated_at')
    .eq('id',id).maybeSingle()
  if(error) fail(event,503,'DEPENDENCY_UNAVAILABLE','Detail PM tidak dapat dimuat.')
  if(!schedule) fail(event,404,'NOT_FOUND','Jadwal PM tidak ditemukan atau berada di luar cakupan Anda.')

  const [equipment,facility,history,files]=await Promise.all([
    supabase.from('equipment').select('id,product_code,serial_number,product_name,status,facility_id,maintenance_counter,last_maintenance_at,category:equipment_categories(category_name,maintenance_interval_days)').eq('id',schedule.equipment_id).maybeSingle(),
    supabase.from('facilities').select('id,name,facility_code,address').eq('id',schedule.facility_id).maybeSingle(),
    supabase.from('maintenance_schedules').select('id,maintenance_type,counter,due_date,status,actual_date,completed_by,notes,checklist,created_at').eq('equipment_id',schedule.equipment_id).order('counter',{ascending:false}),
    supabase.from('file_attachments').select('id,file_name,mime_type,size_bytes,bucket,uploaded_by,is_current,checksum_sha256,created_at').eq('entity_type','PM').eq('entity_id',id).order('created_at',{ascending:false}),
  ])
  if(equipment.error||facility.error||history.error||files.error) fail(event,503,'DEPENDENCY_UNAVAILABLE','Riwayat dan dokumen PM tidak dapat dimuat.')
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  const safeFiles=(files.data||[]).map(({uploaded_by,is_current,checksum_sha256,...file})=>({...file,can_use_as_proof:uploaded_by===identity.id&&is_current===true&&file.bucket==='pm-proofs'&&typeof checksum_sha256==='string'&&checksum_sha256.length===64&&['application/pdf','image/jpeg','image/png'].includes(file.mime_type)&&file.size_bytes>=1&&file.size_bytes<=5242880}))
  return ok(event,{...schedule,equipment:equipment.data,facility:facility.data,history:history.data||[],files:safeFiles})
})
