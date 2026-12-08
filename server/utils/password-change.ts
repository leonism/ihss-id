import type { H3Event } from 'h3'
import { fail } from './auth-contract'
import { requireIdentity } from './identity'
import { createSupabaseServerClient, createSupabaseServiceClient, createSupabaseAnonClient } from './supabase'

type PasswordChangeBody = {
  current_password?: string
  new_password?: string
  currentPassword?: string
  newPassword?: string
}

export async function handlePasswordChange(event: H3Event) {
  const body = (await readBody(event).catch(() => null)) as PasswordChangeBody | null
  const currentPassword = typeof body?.current_password === 'string' ? body.current_password : (typeof body?.currentPassword === 'string' ? body.currentPassword : '')
  const newPassword = typeof body?.new_password === 'string' ? body.new_password : (typeof body?.newPassword === 'string' ? body.newPassword : '')

  if (!newPassword || newPassword.length < 8 || newPassword.length > 200) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const supabase = createSupabaseServerClient(event)
  const identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true, supabase })

  if (!identity.is_first_login) {
    if (!currentPassword) {
      fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi saat ini wajib diisi.', [
        { field: 'current_password', code: 'REQUIRED', message: 'Kata sandi saat ini wajib diisi.' },
      ])
    }
    if (currentPassword === newPassword) {
      fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi baru harus berbeda.')
    }

    // Verify credentials with a separate, non-persistent client so the active
    // cookie session is not replaced by the verification sign-in.
    const verifyClient = createSupabaseAnonClient(event)
    const { error: verifyError } = await verifyClient.auth.signInWithPassword({
      email: identity.email,
      password: currentPassword,
    })
    if (verifyError) {
      fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi saat ini salah.', [
        { field: 'current_password', code: 'INVALID', message: 'Kata sandi saat ini salah.' },
      ])
    }
  } else if (currentPassword && currentPassword === newPassword) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kata sandi baru harus berbeda.')
  }

  const { error: updateError } = await supabase.auth.updateUser({ password: newPassword })
  if (updateError) fail(event, 400, 'VALIDATION_ERROR', 'Gagal memperbarui kata sandi.')

  if (identity.is_first_login) {
    const admin = createSupabaseServiceClient(event)
    const { error: profileError, count } = await admin
      .from('users')
      .update({ is_first_login: false }, { count: 'exact' })
      .eq('id', identity.id)
    if (profileError || count === 0) {
      fail(event, 500, 'INTERNAL_ERROR', 'Password diperbarui tetapi status first-login gagal diperbarui. Hubungi admin.')
    }
  }

  // Keep the current session and revoke the other sessions.
  const { error: signOutError } = await supabase.auth.signOut({ scope: 'others' })
  if (signOutError) {
    fail(event, 500, 'INTERNAL_ERROR', 'Password diperbarui tetapi sesi lain belum dapat dicabut. Silakan coba lagi.')
  }

  setResponseStatus(event, 204)
  return null
}
