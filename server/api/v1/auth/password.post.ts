import { fail } from '../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const currentPassword = typeof body?.current_password === 'string' ? body.current_password : ''
  const newPassword = typeof body?.new_password === 'string' ? body.new_password : ''
  if (!currentPassword || !newPassword || newPassword.length < 8 || newPassword.length > 200) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }
  if (currentPassword === newPassword) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi baru harus berbeda.')
  }

  const supabase = createSupabaseServerClient(event)
  const identity = await requireIdentity(event, { allowMfaPending: true, supabase })

  // Verify current password via sign-in (no password value logged).
  const { error: verifyErr } = await supabase.auth.signInWithPassword({ email: identity.email, password: currentPassword })
  if (verifyErr) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi saat ini salah.', [{ field: 'current_password', code: 'INVALID', message: 'Kata sandi saat ini salah.' }])
  }

  const { error } = await supabase.auth.updateUser({ password: newPassword })
  if (error) {
    fail(event, 400, 'VALIDATION_ERROR', 'Gagal memperbarui kata sandi.')
  }

  // Mark first-login complete server-side (RLS does not allow self-update).
  if (identity.is_first_login) {
    const admin = createSupabaseServiceClient()
    const { error: upErr } = await admin.from('users').update({ is_first_login: false }).eq('id', identity.id)
    if (upErr) fail(event, 500, 'INTERNAL_ERROR', 'Gagal memperbarui profil.')
  }

  // Revoke other sessions globally for this user.
  const admin = createSupabaseServiceClient()
  await (admin.auth.admin as any).signOut(identity.auth_user_id, 'global').catch(() => {})

  setResponseStatus(event, 204)
  return null
})
