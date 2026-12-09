import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { EQUIPMENT_STATUSES, EquipmentValidationError, parseEquipmentPage } from '../../../utils/equipment'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'equipment.read')
  const query = getQuery(event) as Record<string, unknown>
  const invalid = (field: string): never => fail(event, 400, 'VALIDATION_ERROR', 'Filter peralatan tidak valid.', [
    { field, code: 'INVALID_VALUE', message: 'Invalid filter value' },
  ])
  for (const [key, value] of Object.entries(query)) {
    if (!['facility_id', 'status', 'category_id', 'q', 'sort', 'page', 'page_size'].includes(key) || typeof value !== 'string') invalid(key)
  }

  let page: number
  let pageSize: number
  try {
    page = parseEquipmentPage(query.page, 1, 1000000)
    pageSize = parseEquipmentPage(query.page_size, 25, 100)
  } catch (error) {
    if (error instanceof EquipmentValidationError) invalid(error.field === 'pagination' ? String(query.page === undefined ? 'page_size' : 'page') : error.field)
    throw error
  }

  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
  if (query.facility_id !== undefined && !uuid.test(query.facility_id as string)) invalid('facility_id')
  if (query.category_id !== undefined && !uuid.test(query.category_id as string)) invalid('category_id')
  if (query.status !== undefined && !EQUIPMENT_STATUSES.includes(query.status as typeof EQUIPMENT_STATUSES[number])) invalid('status')

  const q = (query.q as string | undefined)?.trim()
  if (q !== undefined && (!q || q.length > 100 || !/^[\p{L}\p{N} .+_-]+$/u.test(q))) invalid('q')
  const sort = (query.sort as string | undefined) ?? '-created_at'
  const sortField = sort.startsWith('-') ? sort.slice(1) : sort
  if (!['serial_number', 'created_at', 'last_maintenance_at'].includes(sortField)) invalid('sort')

  const from = (page - 1) * pageSize
  let request = createSupabaseServerClient(event).from('equipment')
    .select('id, product_code, serial_number, product_name, category_id, facility_id, status, manufacturer, manufacture_date, warranty_expiry, aspak_registered, last_maintenance_at, created_at, updated_at, category:equipment_categories(category_name), facility:facilities(name, facility_code)', { count: 'exact' })
    .order(sortField, { ascending: !sort.startsWith('-'), nullsFirst: false })
    .order('id', { ascending: true })
    .range(from, from + pageSize - 1)

  if (query.facility_id) request = request.eq('facility_id', query.facility_id)
  if (query.category_id) request = request.eq('category_id', query.category_id)
  if (query.status) request = request.eq('status', query.status)
  if (q) request = request.or('serial_number.ilike.%' + q + '%,product_code.ilike.%' + q + '%,product_name.ilike.%' + q + '%')

  const { data, error, count } = await request
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Daftar peralatan tidak dapat dimuat saat ini.')

  const total = count ?? 0
  return {
    success: true,
    data: data || [],
    meta: {
      ...meta(event),
      pagination: { page, page_size: pageSize, total, total_pages: total === 0 ? 0 : Math.ceil(total / pageSize) },
    },
  }
})
