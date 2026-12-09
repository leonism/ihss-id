import { requireCsrf, fail } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import {
  parseScopeMutation,
  raiseUserAdminValidationError,
  updateUserScope,
} from '../../../utils/user-admin'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'user.scope.assign')
  requireCsrf(event)

  const id = getRouterParam(event, 'id') || ''
  if (!UUID_PATTERN.test(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID pengguna tidak valid.')

  const body = await readBody(event).catch(() => null)
  try {
    const payload = parseScopeMutation(body)
    if (payload.role_name && payload.role_name !== '') {
      requirePermission(identity, 'user.role.assign')
    }
    if (id === identity.id) {
      fail(event, 403, 'FORBIDDEN', 'Administrator tidak dapat mengubah cakupan akunnya sendiri.')
    }
    return await updateUserScope(event, id, payload)
  } catch (error) {
    return raiseUserAdminValidationError(event, error)
  }
})
