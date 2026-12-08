import { ok, fail } from '../../../utils/auth-contract'
import { toSessionSummary } from '../../../utils/identity'

export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.refreshSession()
  if (error || !data.session || !data.user) {
    fail(event, 401, 'SESSION_EXPIRED', 'Sesi berakhir. Silakan masuk kembali.')
  }
  const identity = await requireIdentity(event, { supabase, authUserId: data.user.id })
  return ok(event, toSessionSummary(identity, false))
})
