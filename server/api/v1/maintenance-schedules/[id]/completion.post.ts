import { fail, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { commissioningRpc } from '../../../../utils/commissioning'
import { isMaintenanceUuid, MaintenanceValidationError, parseMaintenanceCompletion } from '../../../../utils/maintenance'

export default defineEventHandler(async (event) => {
  const identity=await requireIdentity(event)
  requirePermission(identity,'pm.complete')
  requireCsrf(event)
  const id=getRouterParam(event,'id')||''
  if(!isMaintenanceUuid(id)) fail(event,400,'VALIDATION_ERROR','ID jadwal PM tidak valid.')

  let input: ReturnType<typeof parseMaintenanceCompletion>
  try {
    input=parseMaintenanceCompletion(await readBody(event))
  } catch (error) {
    if(error instanceof MaintenanceValidationError) fail(event,400,'VALIDATION_ERROR',error.message)
    throw error
  }

  const payload={
    schedule_id:id,
    actual_date:input.actual_date,
    proof_file_id:input.proof_file_id,
    checklist:input.checklist,
    notes:input.notes,
  }
  return await commissioningRpc(
    event,
    identity,
    'maintenance-schedules.complete.v1',
    payload,
    'complete_maintenance_schedule',
    {
      p_schedule_id:id,
      p_actual_date:input.actual_date,
      p_proof_file_id:input.proof_file_id,
      p_checklist:input.checklist,
      p_notes:input.notes,
    },
    200,
  )
})
