import { ok } from '../../utils/auth-contract'
import { toSessionSummary } from '../../utils/identity'

export default defineEventHandler(async (event) => {
  // Alias for compatibility.
  const identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true })
  let mfaRequired = false
  if (identity.is_super_admin) {
    const supabase = createSupabaseServerClient(event)
    const { data } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
    mfaRequired = data?.currentLevel !== 'aal2'
  }
  const session = toSessionSummary(identity, mfaRequired)
  return ok(event, session)
})
