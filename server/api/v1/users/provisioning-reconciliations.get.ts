import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'user.create')

  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.rpc('list_user_provisioning_reconciliations')
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Daftar rekonsiliasi provisioning tidak dapat dimuat.')

  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return {
    success: true,
    data: Array.isArray(data) ? data : [],
    meta: meta(event),
  }
})
