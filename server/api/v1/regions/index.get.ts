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
    if (!['province_code', 'city_code', 'q', 'page', 'page_size'].includes(key) || typeof value !== 'string') invalid(key)
  }
  const pageString = (query.page as string | undefined) ?? '1'
  const sizeString = (query.page_size as string | undefined) ?? '25'
  if (!/^[1-9]\d*$/.test(pageString) || !Number.isSafeInteger(Number(pageString)) || Number(pageString) > 1000000) invalid('page')
  if (!/^[1-9]\d*$/.test(sizeString) || Number(sizeString) > 100) invalid('page_size')
  const page = Number(pageString)
  const pageSize = Number(sizeString)
  const q = (query.q as string | undefined)?.trim()
  if (q !== undefined && (!q || q.length > 100 || !/^[\p{L}\p{N} .+-]+$/u.test(q))) invalid('q')
  if (query.province_code !== undefined && !/^[0-9]{2}$/.test(query.province_code as string)) invalid('province_code')
  if (query.city_code !== undefined && !/^[0-9]{4}$/.test(query.city_code as string)) invalid('city_code')
  const from = (page - 1) * pageSize
  let request = createSupabaseServerClient(event).from('regions')
    .select('id, province_name, province_code, city_name, city_code, district_name, district_code', { count: 'exact' })
    .order('province_name', { ascending: true })
    .order('id', { ascending: true })
    .range(from, from + pageSize - 1)
  if (query.province_code) request = request.eq('province_code', query.province_code)
  if (query.city_code) request = request.eq('city_code', query.city_code)
  if (q) request = request.or(`province_name.ilike.%${q}%,city_name.ilike.%${q}%`)
  const { data, error, count } = await request
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Data referensi tidak dapat dimuat saat ini.')
  const total = count ?? 0
  setResponseStatus(event, 200)
  return { success: true, data: data || [], meta: { ...meta(event), pagination: {
    page, page_size: pageSize, total, total_pages: total === 0 ? 0 : Math.ceil(total / pageSize),
  } } }
})
