import { ok, fail } from '../../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  const identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true, supabase })
  if (!identity.is_super_admin) {
    fail(event, 403, 'FORBIDDEN', 'MFA enrollment hanya tersedia untuk super-admin.')
  }

  const factors = await supabase.auth.mfa.listFactors()
  if (factors.error || !factors.data) {
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Status MFA tidak tersedia.')
  }

  const totpFactors = factors.data.totp || []
  if (totpFactors.some(factor => factor.status === 'verified')) {
    fail(event, 403, 'FORBIDDEN', 'Faktor MFA sudah terverifikasi.')
  }

  // A previous enrollment may have been abandoned before QR verification.
  // Remove only this account's unverified TOTP factors so the user can safely
  // restart enrollment. Verified factors are never removed by this route.
  for (const factor of totpFactors.filter(item => item.status !== 'verified')) {
    const { error: cleanupError } = await supabase.auth.mfa.unenroll({ factorId: factor.id })
    if (cleanupError) {
      fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Enrollment MFA sebelumnya tidak dapat dibersihkan.')
    }
  }

  const { data, error } = await supabase.auth.mfa.enroll({ factorType: 'totp' })
  if (error || !data) fail(event, 400, 'VALIDATION_ERROR', 'Gagal memulai enrollment MFA.')

  return ok(event, {
    factor_id: data.id,
    qr_svg: data.totp?.qr_code,
    secret: data.totp?.secret,
  })
})
