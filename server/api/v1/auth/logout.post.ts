import { fail, clearAuthCookies } from '../../../utils/auth-contract'
import { writeAuthAuditEvent } from '../../../utils/audit'

export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) {
    clearAuthCookies(event)
    setResponseStatus(event, 204)
    return null
  }

  const admin = createSupabaseServiceClient(event)
  const { data: appUser, error: profileLookupError } = await admin
    .from('users')
    .select('id')
    .eq('auth_user_id', user.id)
    .maybeSingle()

  const { error } = await supabase.auth.signOut({ scope: 'local' })
  if (error) fail(event, 500, 'INTERNAL_ERROR', 'Gagal keluar sesi.')

  clearAuthCookies(event)
  if (profileLookupError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Catatan audit tidak dapat diverifikasi.')
  if (appUser?.id) await writeAuthAuditEvent(event, { id: appUser.id }, 'LOGOUT')
  setResponseStatus(event, 204)
  return null
})
