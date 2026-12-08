import { ok, fail } from '../../../../utils/auth-contract'

export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  const identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true, supabase })
  if (!identity.is_super_admin) {
    // Contract allows session; we restrict enrollment to super-admin flow for now.
    fail(event, 403, 'FORBIDDEN', 'MFA enrollment tidak diperlukan.')
  }

  const factors = await supabase.auth.mfa.listFactors()
  const hasVerified = (factors.data?.totp || []).some((f: any) => f.status === 'verified')
  if (hasVerified) fail(event, 403, 'FORBIDDEN', 'Faktor MFA sudah terverifikasi.')

  const { data, error } = await supabase.auth.mfa.enroll({ factorType: 'totp' })
  if (error || !data) fail(event, 400, 'VALIDATION_ERROR', 'Gagal memulai enrollment MFA.')

  return ok(event, {
    factor_id: data.id,
    qr_svg: (data as any).totp?.qr_code,
    secret: (data as any).totp?.secret,
  })
})
