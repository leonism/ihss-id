import { ok } from '../../utils/auth-contract'
import { toSessionSummary } from '../../utils/identity'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  return ok(event, toSessionSummary(identity, false))
})
