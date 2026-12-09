import { fail, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission, requireSuperAdmin } from '../../../utils/rbac'
import {
  parseUserProvisioningPayload,
  UserProvisioningValidationError,
} from '../../../utils/user-provisioning'
import { provisionUserAccount } from '../../../utils/user-provisioning-service'
import type { UserProvisioningPayload } from '../../../utils/user-provisioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'user.create')
  requireCsrf(event)

  const idempotencyKey = getHeader(event, 'idempotency-key')
  if (!idempotencyKey) {
    fail(event, 400, 'VALIDATION_ERROR', 'Header Idempotency-Key wajib diisi.', [
      { field: 'Idempotency-Key', code: 'REQUIRED', message: 'Setiap pembuatan pengguna memerlukan kunci idempotensi.' },
    ])
  }

  const rawBody = await readBody(event).catch(() => null)
  let payload: UserProvisioningPayload
  try {
    payload = parseUserProvisioningPayload(rawBody)
  } catch (error) {
    if (error instanceof UserProvisioningValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Data pengguna atau cakupan akses tidak valid.', [
        { field: error.field, code: 'INVALID_VALUE', message: error.message },
      ])
    }
    throw error
  }

  if (payload.role_name === 'PLATFORM_ADMIN') requireSuperAdmin(identity)

  return provisionUserAccount(event, identity, payload, idempotencyKey)
})
