import { requireCsrf } from '../../../../../utils/auth-contract'
import { requireIdentity } from '../../../../../utils/identity'
import { requirePermission } from '../../../../../utils/rbac'
import { commissioningRpc, requireCommissioningUuid } from '../../../../../utils/commissioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'training.verify')
  requireCsrf(event)
  const id = requireCommissioningUuid(getRouterParam(event, 'id'))
  return commissioningRpc(event, identity, 'trainings.verify.v1', { training_id: id }, 'verify_training', { p_training_id: id })
})
