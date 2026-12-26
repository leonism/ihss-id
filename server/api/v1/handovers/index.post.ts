import { fail, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { commissioningRpc } from '../../../utils/commissioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'handover.manage')
  requireCsrf(event)
  const body = await readBody(event).catch(() => null) as Record<string, unknown> | null
  const allowed = ['reference_code','equipment_id']
  if (!body || Object.keys(body).some(k => !allowed.includes(k))
    || typeof body.reference_code !== 'string' || typeof body.equipment_id !== 'string') {
    fail(event, 400, 'VALIDATION_ERROR', 'Data serah terima tidak valid.')
  }
  return commissioningRpc(event, identity, 'handovers.create.v1', body, 'create_handover', {
    p_reference_code: body.reference_code, p_equipment_id: body.equipment_id,
  }, 201)
})
