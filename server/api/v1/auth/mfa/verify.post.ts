import { ok, fail } from '../../../../utils/auth-contract'
import { toSessionSummary } from '../../../../utils/identity'

export default defineEventHandler(async (event) => {
  const body = await readBody(event).catch(() => null)
  const factorId = typeof body?.factor_id === 'string' ? body.factor_id : ''
  const code = typeof body?.code === 'string' ? body.code : ''
  if (!factorId || !code) fail(event, 400, 'VALIDATION_ERROR', 'Data yang dikirim tidak valid.')

  const supabase = createSupabaseServerClient(event)
  const identity = await requireIdentity(event, { allowMfaPending: true, allowFirstLogin: true, supabase })

  const challenge = await supabase.auth.mfa.challenge({ factorId })
  if (challenge.error || !challenge.data) fail(event, 400, 'VALIDATION_ERROR', 'Kode MFA tidak valid atau kedaluwarsa.')

  const verify = await supabase.auth.mfa.verify({ factorId, challengeId: challenge.data.id, code })
  if (verify.error) fail(event, 400, 'VALIDATION_ERROR', 'Kode MFA tidak valid atau kedaluwarsa.')

  return ok(event, toSessionSummary(identity, false))
})
