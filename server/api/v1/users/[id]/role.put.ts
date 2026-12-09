import { requireCsrf, fail } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import {
  assignUserRole,
  parseRoleMutation,
  raiseUserAdminValidationError,
} from '../../../../utils/user-admin'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'user.role.assign')
  requireCsrf(event)

  const id = getRouterParam(event, 'id') || ''
  if (!UUID_PATTERN.test(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID pengguna tidak valid.')

  const body = await readBody(event).catch(() => null)
  try {
    return await assignUserRole(event, id, parseRoleMutation(body))
  } catch (error) {
    return raiseUserAdminValidationError(event, error)
  }
})
