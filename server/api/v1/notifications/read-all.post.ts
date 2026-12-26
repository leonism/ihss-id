import { fail, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'notification.update')
  requireCsrf(event)

  const supabase = createSupabaseServerClient(event)
  const { error } = await supabase.from('notifications')
    .update({ is_read: true })
    .eq('is_read', false)
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Notifikasi belum dapat ditandai sebagai dibaca.')

  setResponseStatus(event, 204)
  return null
})
