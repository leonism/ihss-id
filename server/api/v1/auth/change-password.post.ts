import { fail } from '../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const currentPassword = typeof body?.current_password === 'string' ? body.current_password : (typeof body?.currentPassword === 'string' ? body.currentPassword : '')
  const newPassword = typeof body?.new_password === 'string' ? body.new_password : (typeof body?.newPassword === 'string' ? body.newPassword : '')
  if (!newPassword || newPassword.length < 8 || newPassword.length > 200) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const supabase = createSupabaseServerClient(event)
  const identity = await requireIdentity(event, { allowMfaPending: true, supabase })

  // Contract path prefers current_password. First-login compatibility: allow when no current_password but session is authenticated.
  if (!identity.is_first_login) {
    if (!currentPassword) fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi saat ini wajib diisi.')
    if (currentPassword === newPassword) fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi baru harus berbeda.')
    const { error: verifyErr } = await supabase.auth.signInWithPassword({ email: identity.email, password: currentPassword })
    if (verifyErr) {
      fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi saat ini salah.', [{ field: 'current_password', code: 'INVALID', message: 'Kata sandi saat ini salah.' }])
    }
  } else {
    if (currentPassword && currentPassword === newPassword) {
      fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi baru harus berbeda.')
    }
  }

  const { error } = await supabase.auth.updateUser({ password: newPassword })
  if (error) fail(event, 400, 'VALIDATION_ERROR', 'Gagal memperbarui kata sandi.')

  if (identity.is_first_login) {
    const admin = createSupabaseServiceClient()
    const { error: upErr } = await admin.from('users').update({ is_first_login: false }).eq('id', identity.id)
    if (upErr) fail(event, 500, 'INTERNAL_ERROR', 'Gagal memperbarui profil.')
  }

  const admin = createSupabaseServiceClient()
  await (admin.auth.admin as any).signOut(identity.auth_user_id, 'global').catch(() => {})

  setResponseStatus(event, 204)
  return null
})
