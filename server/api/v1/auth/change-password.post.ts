import { handlePasswordChange } from '../../../utils/password-change'

// Compatibility alias; canonical endpoint is POST /api/v1/auth/password.
export default defineEventHandler(async (event) => {
  return handlePasswordChange(event)
})
