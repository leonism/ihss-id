import type { H3Event } from 'h3'
import type { SupabaseClient } from '@supabase/supabase-js'

export async function requireSuperAdminMfa(event: H3Event, identity: { is_super_admin: boolean }, supabaseClient?: SupabaseClient) {
  if (!identity.is_super_admin) return
  const supabase = supabaseClient || createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
  if (error || !data) {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN', message: 'MFA verification required' } })
  }
  // AAL2 required for super-admin access to normal routes.
  if (data.currentLevel !== 'aal2') {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN', message: 'MFA verification required' } })
  }
}
