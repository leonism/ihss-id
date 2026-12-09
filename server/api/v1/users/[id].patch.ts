import { fail } from '../../../utils/auth-contract'
import { requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { updateUserProfile } from '../../../utils/profile-update'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'user.update')
  requireCsrf(event)

  const id = getRouterParam(event, 'id') || ''
  if (!UUID_PATTERN.test(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID pengguna tidak valid.')
  if (id === identity.id) {
    fail(event, 403, 'FORBIDDEN', 'Gunakan endpoint profil sendiri untuk memperbarui profil akun Anda.')
  }

  const body = await readBody(event).catch(() => null)
  return updateUserProfile(event, identity, id, body)
})
