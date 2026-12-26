import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { isMaintenanceUuid, MaintenanceValidationError, parseMaintenanceDate, parseMaintenancePage } from '../../../utils/maintenance'

const STATUSES = ['BELUM_SELESAI','SELESAI']

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'pm.read')
  const params = getQuery(event) as Record<string, unknown>
  const allowed = new Set(['page','page_size','facility_id','equipment_id','status','due_before','overdue','sort'])
  for (const [key,value] of Object.entries(params)) {
    if (!allowed.has(key) || typeof value !== 'string') {
      fail(event,400,'VALIDATION_ERROR','Filter preventive maintenance tidak valid.',[{field:key,code:'INVALID_VALUE'}])
    }
  }

  let page: number, pageSize: number
  try {
    page = parseMaintenancePage(params.page,1,1000000)
    pageSize = parseMaintenancePage(params.page_size,25,100)
  } catch (error) {
    if (error instanceof MaintenanceValidationError) fail(event,400,'VALIDATION_ERROR',error.message)
    throw error
  }

  const facilityId = typeof params.facility_id==='string' ? params.facility_id : undefined
  const equipmentId = typeof params.equipment_id==='string' ? params.equipment_id : undefined
  if (facilityId && !isMaintenanceUuid(facilityId)) fail(event,400,'VALIDATION_ERROR','ID fasilitas tidak valid.')
  if (equipmentId && !isMaintenanceUuid(equipmentId)) fail(event,400,'VALIDATION_ERROR','ID peralatan tidak valid.')
  const status = typeof params.status==='string' ? params.status : undefined
  if (status && !STATUSES.includes(status)) fail(event,400,'VALIDATION_ERROR','Status PM tidak valid.')

  let dueBefore: string | undefined
  if (typeof params.due_before==='string') {
    try { dueBefore=parseMaintenanceDate(params.due_before) }
    catch (error) {
      if (error instanceof MaintenanceValidationError) fail(event,400,'VALIDATION_ERROR',error.message)
      throw error
    }
  }
  if (params.overdue!==undefined && params.overdue!=='true' && params.overdue!=='false') {
    fail(event,400,'VALIDATION_ERROR','Filter overdue tidak valid.')
  }
  const overdue = params.overdue as string|undefined
  const sort = typeof params.sort==='string' ? params.sort : 'due_date'
  if (sort!=='due_date' && sort!=='-due_date') fail(event,400,'VALIDATION_ERROR','Pengurutan PM tidak valid.')

  const today = new Date().toLocaleDateString('en-CA',{timeZone:'Asia/Jakarta'})
  let request = createSupabaseServerClient(event).from('maintenance_schedules')
    .select('id,equipment_id,facility_id,maintenance_type,counter,due_date,status,actual_date,proof_doc_object_path,completed_by,notes,checklist,created_at,updated_at,equipment:equipment(id,serial_number,product_name,status,maintenance_counter,last_maintenance_at,category:equipment_categories(category_name,maintenance_interval_days)),facility:facilities(id,name,facility_code)',{count:'exact'})
    .order('due_date',{ascending:sort==='due_date'}).order('id',{ascending:true})
    .range((page-1)*pageSize,page*pageSize-1)
  if (facilityId) request=request.eq('facility_id',facilityId)
  if (equipmentId) request=request.eq('equipment_id',equipmentId)
  if (status) request=request.eq('status',status)
  if (dueBefore) request=request.lte('due_date',dueBefore)
  if (overdue==='true') request=request.eq('status','BELUM_SELESAI').lt('due_date',today)
  if (overdue==='false') request=request.or('status.eq.SELESAI,due_date.gte.'+today)

  const {data,error,count}=await request
  if (error) fail(event,503,'DEPENDENCY_UNAVAILABLE','Daftar preventive maintenance tidak dapat dimuat.')
  const total=count??0
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  return {success:true,data:data||[],meta:{...meta(event),pagination:{page,page_size:pageSize,total,total_pages:total?Math.ceil(total/pageSize):0}}}
})
