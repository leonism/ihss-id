import { fail, ok } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { createSupabaseServerClient } from '../../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const tokenHash = typeof body?.token_hash === 'string' ? body.token_hash.trim() : ''
  const code = typeof body?.code === 'string' ? body.code.trim() : ''
  const hasTokenHash = tokenHash.length > 0
  const hasCode = code.length > 0

  if (hasTokenHash === hasCode
    || tokenHash.length > 512
    || code.length > 2048
  ) {
    fail(event, 400, 'VALIDATION_ERROR', 'Tautan undangan tidak valid atau sudah kedaluwarsa.')
  }

  const supabase = createSupabaseServerClient(event)
  const verification = hasTokenHash
    ? await supabase.auth.verifyOtp({ token_hash: tokenHash, type: 'invite' })
    : await supabase.auth.exchangeCodeForSession(code)

  if (verification.error || !verification.data.user || !verification.data.session) {
    fail(event, 400, 'VALIDATION_ERROR', 'Tautan undangan tidak valid atau sudah kedaluwarsa.')
  }

  let identity
  try {
    identity = await requireIdentity(event, {
      allowFirstLogin: true,
      allowMfaPending: true,
      supabase,
      authUserId: verification.data.user.id,
    })
  } catch {
    await supabase.auth.signOut({ scope: 'local' }).catch(() => undefined)
    fail(event, 403, 'FORBIDDEN', 'Akun undangan belum memiliki profil IHSS yang dapat diverifikasi.')
  }

  // createSupabaseServerClient persists the resulting session through the
  // server-only HttpOnly cookie adapter. No browser token storage is needed.
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, {
    accepted: true,
    is_first_login: identity.is_first_login,
  })
})
