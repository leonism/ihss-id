import { fail, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { commissioningRpc } from '../../../utils/commissioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'training.schedule')
  requireCsrf(event)
  const body = await readBody(event).catch(() => null) as Record<string, unknown> | null
  const allowed = ['reference_code','equipment_id','trainer_name','scheduled_date','notes','participants']
  if (!body || Object.keys(body).some(k => !allowed.includes(k))
    || typeof body.reference_code !== 'string' || typeof body.equipment_id !== 'string'
    || (body.trainer_name !== undefined && typeof body.trainer_name !== 'string')
    || (body.scheduled_date !== undefined && typeof body.scheduled_date !== 'string')
    || (body.notes !== undefined && typeof body.notes !== 'string')
    || (body.participants !== undefined && (!Array.isArray(body.participants) || body.participants.length > 100))) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data jadwal pelatihan tidak valid.')
  }
  return commissioningRpc(event, identity, 'trainings.create.v1', body, 'create_training', {
    p_reference_code: body.reference_code, p_equipment_id: body.equipment_id,
    p_trainer_name: body.trainer_name ?? null, p_scheduled_date: body.scheduled_date ?? null,
    p_notes: body.notes ?? null, p_participants: Array.isArray(body.participants) ? body.participants : [],
  }, 201)
})
