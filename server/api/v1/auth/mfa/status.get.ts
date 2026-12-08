import { ok, fail } from '../../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true })
  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
  if (error || !data) fail(event, 500, 'INTERNAL_ERROR', 'MFA status unavailable')
  const factors = await supabase.auth.mfa.listFactors()
  if (factors.error || !factors.data) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Faktor MFA tidak tersedia.')
  return ok(event, {
    is_super_admin: identity.is_super_admin,
    currentLevel: data.currentLevel,
    nextLevel: data.nextLevel,
    factors: factors.data ?? null,
  })
})
