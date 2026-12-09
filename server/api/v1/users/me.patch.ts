import { requireCsrf, fail } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { updateUserProfile } from '../../../utils/profile-update'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'profile.update')
  requireCsrf(event)

  const body = await readBody(event).catch(() => null)
  return updateUserProfile(event, identity, identity.id, body)
})
