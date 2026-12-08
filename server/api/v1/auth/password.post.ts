import { handlePasswordChange } from '../../../utils/password-change'

export default defineEventHandler(async (event) => {
  return handlePasswordChange(event)
})
