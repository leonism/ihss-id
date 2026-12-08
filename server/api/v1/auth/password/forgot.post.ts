import { fail } from '../../../../utils/auth-contract'
import { rateLimit as rateLimitCheck } from '../../../../utils/rate-limit'

function looksLikeEmail(v: string) { return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v) }

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const identifier = typeof body?.identifier === 'string' ? body.identifier.trim().toLowerCase() : ''
  if (!identifier || identifier.length > 100) fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')

  const ip = getRequestIP(event, { xForwardedFor: true }) || 'unknown'
  if (!(rateLimitCheck as any)(`pwforgot:${ip}`, 10, 900000)) {
    setHeader(event, 'Retry-After', 900)
    fail(event, 429, 'RATE_LIMITED', 'Terlalu banyak percobaan. Coba lagi nanti.')
  }

  let email = looksLikeEmail(identifier) ? identifier : ''
  if (!email) {
    const admin = createSupabaseServiceClient()
    const { data } = await admin.from('users').select('email,is_active').ilike('username', identifier).maybeSingle()
    if (data?.email && data.is_active) email = String(data.email).toLowerCase()
  }

  if (email) {
    const supabase = createSupabaseServerClient(event)
    const redirectTo = `${useRuntimeConfig().public.appUrl}/reset-password`
    await supabase.auth.resetPasswordForEmail(email, { redirectTo }).catch(() => {})
  }

  setResponseStatus(event, 202)
  return { success: true, data: { accepted: true }, meta: { request_id: getHeader(event,'x-request-id') || `req_${crypto.randomUUID()}`, timestamp: new Date().toISOString() } }
})
