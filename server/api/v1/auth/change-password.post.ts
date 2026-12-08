export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const newPassword = typeof body?.newPassword === 'string' ? body.newPassword : ''
  if (newPassword.length < 8 || newPassword.length > 200) {
    throw createError({ statusCode: 400, statusMessage: 'Invalid password' })
  }

  const identity = await requireIdentity(event, { allowMfaPending: true })
  const supabase = createSupabaseServerClient(event)
  const { error } = await supabase.auth.updateUser({ password: newPassword })
  if (error) {
    throw createError({ statusCode: 400, statusMessage: 'Password update failed' })
  }

  // Mark first-login complete server-side (RLS does not allow self-update).
  const admin = createSupabaseServiceClient()
  const { error: upErr } = await admin
    .from('users')
    .update({ is_first_login: false })
    .eq('id', identity.appUserId)
  if (upErr) {
    throw createError({ statusCode: 500, statusMessage: 'Profile update failed' })
  }

  return { success: true, meta: { request_id: crypto.randomUUID(), timestamp: new Date().toISOString() } }
})
