import { fail } from '../../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const code = typeof body?.code === 'string' ? body.code : ''
  const password = typeof body?.password === 'string' ? body.password : ''
  if (!code || !password || password.length < 8 || password.length > 200) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const supabase = createSupabaseServerClient(event)
  // Supabase recovery links provide token_hash/code; support recovery token hash.
  const { data, error } = await supabase.auth.verifyOtp({ token_hash: code, type: 'recovery' as any })
  if (error || !data.user) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kode pemulihan tidak valid atau kedaluwarsa.')
  }

  const { error: upErr } = await supabase.auth.updateUser({ password })
  if (upErr) fail(event, 400, 'VALIDATION_ERROR', 'Gagal memperbarui kata sandi.')

  // Revoke all sessions after reset.
  const { error: signOutErr } = await supabase.auth.signOut({ scope: 'global' })
  if (signOutErr) fail(event, 500, 'INTERNAL_ERROR', 'Sesi tidak dapat dicabut setelah reset password.')

  setResponseStatus(event, 204)
  return null
})
