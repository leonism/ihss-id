import { ok, fail } from '../../../../utils/auth-contract'
import { toSessionSummary } from '../../../../utils/identity'
import { shouldRecordMfaEnrollment, writeAuthAuditEvent } from '../../../../utils/audit'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const factorId = typeof body?.factor_id === 'string' ? body.factor_id : ''
  const code = typeof body?.code === 'string' ? body.code : ''
  if (!factorId || !/^\d{6}$/.test(code)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')
  }

  const supabase = createSupabaseServerClient(event)
  const identity = await requireIdentity(event, {
    allowMfaPending: true,
    allowFirstLogin: true,
    supabase,
  })
  if (!identity.is_super_admin) {
    fail(event, 403, 'FORBIDDEN', 'MFA enrollment hanya tersedia untuk super-admin.')
  }

  const factors = await supabase.auth.mfa.listFactors()
  if (factors.error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Status MFA tidak tersedia.')
  const ownedFactor = (factors.data?.totp || []).find(factor => factor.id === factorId)
  if (!ownedFactor) fail(event, 403, 'FORBIDDEN', 'Faktor MFA tidak dimiliki akun ini.')

  const isFirstEnrollment = ownedFactor.status !== 'verified'

  const isFirstEnrollment = shouldRecordMfaEnrollment(ownedFactor.status)

  const challenge = await supabase.auth.mfa.challenge({ factorId })
  if (challenge.error || !challenge.data) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kode MFA tidak valid atau kedaluwarsa.')
  }

  const verification = await supabase.auth.mfa.verify({
    factorId,
    challengeId: challenge.data.id,
    code,
  })
  if (verification.error) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kode MFA tidak valid atau kedaluwarsa.')
  }

  const assurance = await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
  if (assurance.error || assurance.data?.currentLevel !== 'aal2') {
    fail(event, 403, 'FORBIDDEN', 'Verifikasi MFA belum mencapai AAL2.')
  }

  if (isFirstEnrollment) await writeAuthAuditEvent(event, identity, 'MFA_ENROLLED')
  return ok(event, toSessionSummary(identity, false))
})
