import type { H3Event } from 'h3'
import { ok, fail } from '../../../utils/auth-contract'
import { reserveAuthenticationAttempts } from '../../../utils/rate-limit'
import { requireIdentity, toSessionSummary, type AppIdentity } from '../../../utils/identity'
import { writeAuthAuditEvent, writeLoginFailureAuditEvent } from '../../../utils/audit'
import { logStructuredEvent } from '../../../utils/structured-log'

function looksLikeEmail(value: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)
}

function normalizeIdentifier(value: string) {
  return value.trim().toLowerCase()
}

async function safeRelease(event: H3Event, lease: { release: () => Promise<void> } | null) {
  if (!lease) return
  try { await lease.release() } catch {
    logStructuredEvent(event, 'error', 'auth.rate_limit_lease_release_failed', { module: 'auth', operation: 'rate_limit_release', error_code: 'RATE_LIMIT_RELEASE_FAILED', actor_type: 'SYSTEM' })
  }
}

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const identifier = normalizeIdentifier(typeof body?.identifier === 'string' ? body.identifier : '')
  const password = typeof body?.password === 'string' ? body.password : ''

  if (!identifier || !password || identifier.length > 100 || password.length > 1024) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const attemptLease = await reserveAuthenticationAttempts(event, identifier)
  if (!attemptLease.allowed) {
    setHeader(event, 'Retry-After', attemptLease.retryAfterSeconds)
    fail(event, 429, 'RATE_LIMITED', 'Terlalu banyak percobaan. Coba lagi nanti.')
  }

  let email = identifier
  if (!looksLikeEmail(identifier)) {
    const admin = createSupabaseServiceClient(event)
    const { data, error: lookupError } = await admin
      .from('users')
      .select('email, is_active')
      .ilike('username', identifier)
      .maybeSingle()

    if (lookupError) {
      await safeRelease(event, attemptLease)
      fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan autentikasi tidak tersedia.')
    }
    if (!data?.email || !data.is_active) {
      // Mandatory audit: do not reveal account existence; do not discard audit failure.
      await writeLoginFailureAuditEvent(event, identifier, data?.email ? 'inactive_account' : 'unknown_identifier')
      fail(event, 401, 'UNAUTHENTICATED', 'Nama pengguna/email atau kata sandi salah.')
    }
    email = String(data.email).toLowerCase()
  }

  const supabase = createSupabaseServerClient(event)
  let signInResult: Awaited<ReturnType<typeof supabase.auth.signInWithPassword>>
  try {
    signInResult = await supabase.auth.signInWithPassword({ email, password })
  } catch {
    await safeRelease(event, attemptLease)
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan autentikasi tidak tersedia.')
  }

  if (signInResult.error) {
    const status = signInResult.error.status || 0
    if (status >= 500 || status === 429) {
      await safeRelease(event, attemptLease)
      fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Layanan autentikasi tidak tersedia.')
    }
    await writeLoginFailureAuditEvent(event, identifier, 'invalid_credentials')
    fail(event, 401, 'UNAUTHENTICATED', 'Nama pengguna/email atau kata sandi salah.')
  }

  const { data } = signInResult
  if (!data.session || !data.user) {
    await writeLoginFailureAuditEvent(event, identifier, 'invalid_credentials')
    fail(event, 401, 'UNAUTHENTICATED', 'Nama pengguna/email atau kata sandi salah.')
  }

  let identity: AppIdentity
  try {
    identity = await requireIdentity(event, {
      allowMfaPending: true,
      allowFirstLogin: true,
      supabase,
      authUserId: data.user.id,
    })
  } catch (identityError) {
    // Preserve local sign-out/session cleanup before mandatory audit.
    try { await supabase.auth.signOut({ scope: 'local' }) } catch (cleanupError) {
      logStructuredEvent(event, 'error', 'auth.local_session_cleanup_failed', { module: 'auth', operation: 'local_sign_out', error_code: 'SESSION_CLEANUP_FAILED', actor_type: 'SYSTEM' })
    }
    await writeLoginFailureAuditEvent(event, identifier, 'identity_unresolved')
    fail(event, 401, 'UNAUTHENTICATED', 'Nama pengguna/email atau kata sandi salah.')
  }

  try {
    await writeAuthAuditEvent(event, identity, 'LOGIN')
  } catch (auditError) {
    try { await supabase.auth.signOut({ scope: 'local' }) } catch (cleanupError) {
      logStructuredEvent(event, 'error', 'auth.local_session_cleanup_failed', { module: 'auth', operation: 'local_sign_out_after_audit_failure', error_code: 'SESSION_CLEANUP_FAILED', actor_type: 'SYSTEM' })
    }
    await safeRelease(event, attemptLease)
    throw auditError
  }

  await safeRelease(event, attemptLease)

  if (identity.is_super_admin) {
    const { data: aal, error: aalErr } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
    const currentLevel = (!aalErr && aal?.currentLevel) ? aal.currentLevel : 'aal1'
    if (currentLevel !== 'aal2') {
      const factors = await supabase.auth.mfa.listFactors()
      const verifiedTotp = (factors.data?.totp || []).some(factor => factor.status === 'verified')
      return ok(event, { mfa_required: true, enrollment_required: !verifiedTotp })
    }
  }

  return ok(event, toSessionSummary(identity, false))
})
