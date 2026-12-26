import { fail, ok } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

const STAGES = {
  test: ['DELIVERED','INSTALLATION','FUNCTIONAL_TEST'],
  training: ['FUNCTIONAL_TEST','TRAINING'],
  handover: ['TRAINING'],
} as const

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity,'equipment.read')
  const query = getQuery(event)
  const stage = String(query.stage || '')
  if (!Object.hasOwn(STAGES,stage)) fail(event,400,'VALIDATION_ERROR','Tahap commissioning tidak valid.')
  const page = Math.max(1,Math.min(10000,Number(query.page)||1))
  const pageSize = Math.max(1,Math.min(100,Number(query.page_size)||50))
  const {data,error,count} = await createSupabaseServerClient(event).from('equipment')
    .select('id,serial_number,product_name,status,facility_id', {count:'exact'})
    .in('status',STAGES[stage as keyof typeof STAGES])
    .order('serial_number',{ascending:true})
    .range((page-1)*pageSize,page*pageSize-1)
  if(error) fail(event,503,'DEPENDENCY_UNAVAILABLE','Daftar peralatan commissioning tidak dapat dimuat.')
  setHeader(event,'Cache-Control','private, no-store, max-age=0')
  return ok(event,{items:data||[],pagination:{page,page_size:pageSize,total:count||0,total_pages:Math.ceil((count||0)/pageSize)}})
})
