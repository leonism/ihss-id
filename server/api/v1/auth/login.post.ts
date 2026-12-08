import { ok, fail } from '../../../utils/auth-contract'
import { rateLimit as rateLimitCheck } from '../../../utils/rate-limit'
import { toSessionSummary } from '../../../utils/identity'

function looksLikeEmail(v: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v)
}

function normalizeIdentifier(v: string) {
  return v.trim().toLowerCase()
}

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const identifierRaw = typeof body?.identifier === 'string' ? body.identifier : ''
  const password = typeof body?.password === 'string' ? body.password : ''
  const identifier = normalizeIdentifier(identifierRaw)

  if (!identifier || !password || identifier.length > 100 || password.length > 1024) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const ip = getRequestIP(event, { xForwardedFor: true }) || 'unknown'
  const idKey = `login:id:${identifier}`
  const ipKey = `login:ip:${ip}`
  if (!(rateLimitCheck as any)(idKey, 5, 900000) || !(rateLimitCheck as any)(ipKey, 20, 900000)) {
    setHeader(event, 'Retry-After', 900)
    fail(event, 429, 'RATE_LIMITED', 'Terlalu banyak percobaan. Coba lagi nanti.')
  }

  let email = identifier
  if (!looksLikeEmail(identifier)) {
    // Trusted server-side lookup. Never reveal whether identifier exists.
    const admin = createSupabaseServiceClient()
    const { data } = await admin
      .from('users')
      .select('email, is_active')
      .ilike('username', identifier)
      .maybeSingle()
    if (!data?.email || !data.is_active) {
      fail(event, 401, 'UNAUTHENTICATED', 'Nama pengguna/email atau kata sandi salah.')
    }
    email = String((data as any).email).toLowerCase()
  }

  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.signInWithPassword({ email, password })
  if (error || !data.session || !data.user) {
    fail(event, 401, 'UNAUTHENTICATED', 'Nama pengguna/email atau kata sandi salah.')
  }

  // Resolve app identity using same request auth result (avoids response-cookie race).
  let identity
  try {
    identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true, supabase, authUserId: data.user.id })
  } catch (e: any) {
    // Do not leave usable session for unmapped/inactive users.
    await supabase.auth.signOut().catch(() => {})
    fail(event, 401, 'UNAUTHENTICATED', 'Nama pengguna/email atau kata sandi salah.')
  }

  // Super-admin MFA policy: require AAL2 before normal access.
  if (identity.is_super_admin) {
    const { data: aal, error: aalErr } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
    const currentLevel = (!aalErr && aal?.currentLevel) ? aal.currentLevel : 'aal1'
    if (currentLevel !== 'aal2') {
      const factors = await supabase.auth.mfa.listFactors()
      const verifiedTotp = (factors.data?.totp || []).some((f: any) => f.status === 'verified')
      return ok(event, { mfa_required: true, enrollment_required: !verifiedTotp })
    }
  }

  return ok(event, toSessionSummary(identity, false))
})
