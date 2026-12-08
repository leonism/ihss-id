import type { H3Event } from 'h3'

export async function requireSuperAdminMfa(event: H3Event, identity: { isSuperAdmin: boolean }) {
  if (!identity.isSuperAdmin) return
  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
  if (error || !data) {
    throw createError({ statusCode: 403, statusMessage: 'MFA verification required' })
  }
  // AAL2 required for super-admin access to normal routes.
  if (data.currentLevel !== 'aal2') {
    throw createError({ statusCode: 403, statusMessage: 'MFA verification required' })
  }
}
