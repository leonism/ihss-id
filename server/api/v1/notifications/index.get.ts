import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import {
  isNotificationType,
  NotificationValidationError,
  parseNotificationPage,
  parseNotificationReadFilter,
} from '../../../utils/notifications'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'notification.read')
  const query = getQuery(event) as Record<string, unknown>
  const allowed = new Set(['page', 'page_size', 'is_read', 'type'])
  for (const [key, value] of Object.entries(query)) {
    if (!allowed.has(key) || typeof value !== 'string') {
      fail(event, 400, 'VALIDATION_ERROR', 'Filter notifikasi tidak valid.', [{ field: key, code: 'INVALID_VALUE' }])
    }
  }

  let page: number
  let pageSize: number
  let isRead: boolean | undefined
  try {
    page = parseNotificationPage(query.page, 1, 1000000)
    pageSize = parseNotificationPage(query.page_size, 25, 100)
    isRead = parseNotificationReadFilter(query.is_read)
  } catch (error) {
    if (error instanceof NotificationValidationError) {
      fail(event, 400, 'VALIDATION_ERROR', error.message)
    }
    throw error
  }

  const type = typeof query.type === 'string' ? query.type : undefined
  if (type && !isNotificationType(type)) {
    fail(event, 400, 'VALIDATION_ERROR', 'Jenis notifikasi tidak valid.', [{ field: 'type', code: 'INVALID_VALUE' }])
  }

  const supabase = createSupabaseServerClient(event)
  let request = supabase.from('notifications')
    .select('id,type,title,body,reference_id,reference_type,is_read,created_at', { count: 'exact' })
    .order('created_at', { ascending: false })
    .order('id', { ascending: false })
    .range((page - 1) * pageSize, page * pageSize - 1)
  if (isRead !== undefined) request = request.eq('is_read', isRead)
  if (type) request = request.eq('type', type)

  const [list, unread] = await Promise.all([
    request,
    supabase.from('notifications').select('id', { count: 'exact', head: true }).eq('is_read', false),
  ])
  if (list.error || unread.error) {
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Notifikasi tidak dapat dimuat.')
  }

  const total = list.count ?? 0
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return {
    success: true,
    data: list.data || [],
    meta: {
      ...meta(event),
      pagination: { page, page_size: pageSize, total, total_pages: total ? Math.ceil(total / pageSize) : 0 },
      unread_count: unread.count ?? 0,
    },
  }
})
