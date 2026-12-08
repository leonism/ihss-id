import { ok } from '../../../utils/auth-contract'
import { toSessionSummary } from '../../../utils/identity'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true })
  let mfaRequired = false
  if (identity.is_super_admin) {
    const supabase = createSupabaseServerClient(event)
    const { data } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
    mfaRequired = data?.currentLevel !== 'aal2'
  }
  if (identity.is_super_admin && mfaRequired) {
    // Return limited session summary; no normal permissions elevated beyond auth baseline.
    return ok(event, { ...toSessionSummary(identity, true), permissions: ['auth.session'] })
  }
  return ok(event, toSessionSummary(identity, false))
})
