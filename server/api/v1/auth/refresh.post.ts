import { ok, fail } from '../../../utils/auth-contract'
import { toSessionSummary } from '../../../utils/identity'

export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.refreshSession()
  if (error || !data.session || !data.user) {
    fail(event, 401, 'SESSION_EXPIRED', 'Sesi berakhir. Silakan masuk kembali.')
  }

  const identity = await requireIdentity(event, {
    supabase,
    authUserId: data.user.id,
    allowMfaPending: true,
    allowFirstLogin: true,
  })

  let mfaRequired = false
  if (identity.is_super_admin) {
    const { data: assurance } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
    mfaRequired = assurance?.currentLevel !== 'aal2'
  }

  return ok(event, toSessionSummary(identity, mfaRequired))
})
