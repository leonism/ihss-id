import { fail, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { commissioningRpc, requireCommissioningUuid } from '../../../../utils/commissioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'test.verify')
  requireCsrf(event)
  const id = requireCommissioningUuid(getRouterParam(event, 'id'))
  const payload = { functional_test_id: id }
  return commissioningRpc(event, identity, 'functional-tests.verify.v1', payload, 'verify_functional_test', { p_test_id: id })
})
