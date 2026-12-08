export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event, { allowMfaPending: true })
  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
  if (error || !data) throw createError({ statusCode: 500, statusMessage: 'MFA status unavailable' })
  const factors = await supabase.auth.mfa.listFactors()
  return {
    success: true,
    data: {
      isSuperAdmin: identity.isSuperAdmin,
      currentLevel: data.currentLevel,
      nextLevel: data.nextLevel,
      factors: factors.data ?? null,
    },
    meta: { request_id: crypto.randomUUID(), timestamp: new Date().toISOString() },
  }
})
