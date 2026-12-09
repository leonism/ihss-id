import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'reference.read')

  const query = getQuery(event) as Record<string, unknown>
  const invalid = (field: string): never => fail(event, 400, 'VALIDATION_ERROR', 'Filter tidak valid.', [
    { field, code: 'INVALID_VALUE', message: 'Invalid filter value' },
  ])

  for (const [key, value] of Object.entries(query)) {
    if (!['q', 'page', 'page_size'].includes(key) || typeof value !== 'string') invalid(key)
  }

  const pageString = (query.page as string | undefined) ?? '1'
  const sizeString = (query.page_size as string | undefined) ?? '25'
  if (!/^[1-9]\d*$/.test(pageString) || !Number.isSafeInteger(Number(pageString)) || Number(pageString) > 1000000) invalid('page')
  if (!/^[1-9]\d*$/.test(sizeString) || Number(sizeString) > 100) invalid('page_size')

  const page = Number(pageString)
  const pageSize = Number(sizeString)
  const q = (query.q as string | undefined)?.trim()
  if (q !== undefined && (!q || q.length > 100 || !/^[\p{L}\p{N} .+-]+$/u.test(q))) invalid('q')

  const from = (page - 1) * pageSize
  let request = createSupabaseServerClient(event).from('equipment_categories')
    .select('id, category_name, description, maintenance_interval_days, default_maintenance_type', { count: 'exact' })
    .order('category_name', { ascending: true })
    .order('id', { ascending: true })
    .range(from, from + pageSize - 1)

  if (q) request = request.or('category_name.ilike.%' + q + '%,description.ilike.%' + q + '%')

  const { data, error, count } = await request
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Data kategori peralatan tidak dapat dimuat saat ini.')

  const total = count ?? 0
  return {
    success: true,
    data: data || [],
    meta: {
      ...meta(event),
      pagination: {
        page,
        page_size: pageSize,
        total,
        total_pages: total === 0 ? 0 : Math.ceil(total / pageSize),
      },
    },
  }
})
