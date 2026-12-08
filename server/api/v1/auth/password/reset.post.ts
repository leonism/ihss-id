import { fail, clearAuthCookies } from '../../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const tokenHash = typeof body?.token_hash === 'string' ? body.token_hash : ''
  const code = typeof body?.code === 'string' ? body.code : ''
  const password = typeof body?.password === 'string' ? body.password : ''

  if ((!tokenHash && !code) || (tokenHash && code) || !password || password.length < 8 || password.length > 200) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const supabase = createSupabaseServerClient(event)
  const verification = tokenHash
    ? await supabase.auth.verifyOtp({ token_hash: tokenHash, type: 'recovery' })
    : await supabase.auth.exchangeCodeForSession(code)

  if (verification.error || !verification.data.user || !verification.data.session) {
    fail(event, 400, 'VALIDATION_ERROR', 'Tautan pemulihan tidak valid atau sudah kedaluwarsa.')
  }

  const { error: passwordError } = await supabase.auth.updateUser({ password })
  if (passwordError) fail(event, 400, 'VALIDATION_ERROR', 'Gagal memperbarui kata sandi.')

  // Recovery invalidates all prior sessions, including the temporary recovery
  // session. Never claim success if Supabase reports that revocation failed.
  const { error: signOutError } = await supabase.auth.signOut({ scope: 'global' })
  if (signOutError) {
    fail(event, 500, 'INTERNAL_ERROR', 'Password diperbarui tetapi sesi belum dapat dicabut. Hubungi administrator.')
  }

  clearAuthCookies(event)
  setResponseStatus(event, 204)
  return null
})
