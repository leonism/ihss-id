import { fail, clearAuthCookies } from '../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) {
    clearAuthCookies(event)
    setResponseStatus(event, 204)
    return null
  }

  const { error } = await supabase.auth.signOut({ scope: 'local' })
  if (error) fail(event, 500, 'INTERNAL_ERROR', 'Gagal keluar sesi.')

  clearAuthCookies(event)
  setResponseStatus(event, 204)
  return null
})
