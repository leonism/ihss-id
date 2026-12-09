import { fail, ok } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { createSupabaseServerClient } from '../../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const tokenHash = typeof body?.token_hash === 'string' ? body.token_hash.trim() : ''
  const accessToken = typeof body?.access_token === 'string' ? body.access_token.trim() : ''
  const refreshToken = typeof body?.refresh_token === 'string' ? body.refresh_token.trim() : ''
  if (body && typeof body === 'object' && !Array.isArray(body)) {
    const allowedFields = new Set(['token_hash', 'access_token', 'refresh_token'])
    if (Object.keys(body).some(key => !allowedFields.has(key))) {
      fail(event, 400, 'VALIDATION_ERROR', 'Tautan undangan tidak valid atau sudah kedaluwarsa.')
    }
  }

  const hasTokenHash = tokenHash.length > 0
  const hasTokenPair = accessToken.length > 0 && refreshToken.length > 0
  const hasPartialTokenPair = Boolean(accessToken) !== Boolean(refreshToken)

  if (hasTokenHash === hasTokenPair
    || hasPartialTokenPair
    || tokenHash.length > 512
    || accessToken.length > 8192
    || refreshToken.length > 8192
  ) {
    fail(event, 400, 'VALIDATION_ERROR', 'Tautan undangan tidak valid atau sudah kedaluwarsa.')
  }

  const supabase = createSupabaseServerClient(event)
  const verification = hasTokenHash
    ? await supabase.auth.verifyOtp({ token_hash: tokenHash, type: 'invite' })
    : await supabase.auth.setSession({
        access_token: accessToken,
        refresh_token: refreshToken,
      })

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
  // server-only HttpOnly cookie adapter. The browser never stores this session.
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, {
    accepted: true,
    is_first_login: identity.is_first_login,
  })
})
