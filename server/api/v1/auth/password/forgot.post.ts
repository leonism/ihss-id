import { fail } from '../../../../utils/auth-contract'
import { reservePasswordRecoveryAttempt } from '../../../../utils/rate-limit'

function looksLikeEmail(value: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)
}

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const identifier = typeof body?.identifier === 'string' ? body.identifier.trim().toLowerCase() : ''
  if (!identifier || identifier.length > 100) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const attemptLease = await reservePasswordRecoveryAttempt(event, identifier)
  if (!attemptLease.allowed) {
    setHeader(event, 'Retry-After', attemptLease.retryAfterSeconds)
    fail(event, 429, 'RATE_LIMITED', 'Terlalu banyak percobaan. Coba lagi nanti.')
  }

  let email = looksLikeEmail(identifier) ? identifier : ''
  if (!email) {
    const admin = createSupabaseServiceClient(event)
    const { data } = await admin
      .from('users')
      .select('email,is_active')
      .ilike('username', identifier)
      .maybeSingle()
    if (data?.email && data.is_active) email = String(data.email).toLowerCase()
  }

  if (email) {
    const config = useRuntimeConfig(event)
    const supabase = createSupabaseServerClient(event)
    const redirectTo = `${String(config.public.appUrl).replace(/\/$/, '')}/reset-password`
    // The same response is returned if delivery fails or the account is absent.
    await supabase.auth.resetPasswordForEmail(email, { redirectTo }).catch(() => {})
  }

  setResponseStatus(event, 202)
  return {
    success: true,
    data: { accepted: true },
    meta: { request_id: getHeader(event, 'x-request-id') || `req_${crypto.randomUUID()}`, timestamp: new Date().toISOString() },
  }
})
