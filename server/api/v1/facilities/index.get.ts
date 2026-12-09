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
    if (!['ids', 'region_id', 'facility_type', 'is_active', 'q', 'sort', 'page', 'page_size'].includes(key) || typeof value !== 'string') invalid(key)
  }
  const idsValue = query.ids as string | undefined
  const ids = idsValue?.split(',') || []
  const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  if (idsValue !== undefined && (!idsValue || ids.length > 100 || ids.some(id => !uuidPattern.test(id)) || new Set(ids).size !== ids.length)) invalid('ids')
  const pageString = (query.page as string | undefined) ?? '1'
  const sizeString = (query.page_size as string | undefined) ?? '25'
  if (!/^[1-9]\d*$/.test(pageString) || !Number.isSafeInteger(Number(pageString)) || Number(pageString) > 1000000) invalid('page')
  if (!/^[1-9]\d*$/.test(sizeString) || Number(sizeString) > 100) invalid('page_size')
  const page = Number(pageString)
  const pageSize = Number(sizeString)
  const q = (query.q as string | undefined)?.trim()
  if (q !== undefined && (!q || q.length > 100 || !/^[\p{L}\p{N} .+-]+$/u.test(q))) invalid('q')
  if (query.region_id !== undefined && !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(query.region_id as string)) invalid('region_id')
  if (query.facility_type !== undefined && !['PUSKESMAS', 'RSUD', 'RSIA', 'RS_RUJUKAN', 'KLINIK'].includes(query.facility_type as string)) invalid('facility_type')
  if (query.is_active !== undefined && !['true', 'false'].includes(query.is_active as string)) invalid('is_active')
  const sort = (query.sort as string | undefined) ?? 'name'
  if (!['name', '-name', 'facility_code', '-facility_code'].includes(sort)) invalid('sort')
  const from = (page - 1) * pageSize
  let request = createSupabaseServerClient(event).from('facilities')
    .select('id, facility_code, name, facility_type, region_id, is_active, region:regions!facilities_region_id_fkey(province_name, province_code, city_name, city_code, district_name, district_code)', { count: 'exact' })
    .order(sort.startsWith('-') ? sort.slice(1) : sort, { ascending: !sort.startsWith('-') })
    .order('id', { ascending: true })
    .range(from, from + pageSize - 1)
  if (ids.length) request = request.in('id', ids)
  if (query.region_id) request = request.eq('region_id', query.region_id)
  if (query.facility_type) request = request.eq('facility_type', query.facility_type)
  if (query.is_active !== undefined) request = request.eq('is_active', query.is_active === 'true')
  if (q) request = request.or(`name.ilike.%${q}%,facility_code.ilike.%${q}%`)
  const { data, error, count } = await request
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Data referensi tidak dapat dimuat saat ini.')
  const total = count ?? 0
  setResponseStatus(event, 200)
  return { success: true, data: data || [], meta: { ...meta(event), pagination: {
    page, page_size: pageSize, total, total_pages: total === 0 ? 0 : Math.ceil(total / pageSize),
  } } }
})
