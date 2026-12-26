import { fail, ok, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../utils/supabase'

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'notification.update')
  requireCsrf(event)

  const id = getRouterParam(event, 'id') || ''
  if (!UUID.test(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID notifikasi tidak valid.')

  const body = await readBody(event).catch(() => null)
  if (!body || typeof body !== 'object' || Array.isArray(body)
    || Object.keys(body).length !== 1 || body.is_read !== true) {
    fail(event, 400, 'VALIDATION_ERROR', 'Hanya perubahan is_read menjadi true yang diizinkan.')
  }

  const supabase = createSupabaseServerClient(event)
  const { data: current, error: readError } = await supabase
    .from('notifications').select('id,is_read').eq('id', id).maybeSingle()
  if (readError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Notifikasi tidak dapat diperbarui.')
  if (!current) fail(event, 404, 'NOT_FOUND', 'Notifikasi tidak ditemukan.')

  if (current.is_read) return ok(event, { id: current.id, is_read: true })

  const { data, error } = await supabase.from('notifications')
    .update({ is_read: true })
    .eq('id', id)
    .eq('is_read', false)
    .select('id,is_read')
    .maybeSingle()
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Notifikasi tidak dapat diperbarui.')
  if (data) return ok(event, data)

  const { data: refreshed, error: refreshError } = await supabase
    .from('notifications').select('id,is_read').eq('id', id).maybeSingle()
  if (refreshError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Status notifikasi tidak dapat dipastikan.')
  if (refreshed?.is_read) return ok(event, { id: refreshed.id, is_read: true })
  fail(event, 404, 'NOT_FOUND', 'Notifikasi tidak ditemukan.')
})
