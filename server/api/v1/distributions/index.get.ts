import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { DistributionValidationError, DISTRIBUTION_STATUSES, parseDistributionPage } from '../../../utils/distributions'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'distribution.read')
  const params = getQuery(event) as Record<string, unknown>
  const allowed = new Set(['page', 'page_size', 'status', 'facility_id', 'from', 'to', 'q', 'sort'])
  for (const [key, value] of Object.entries(params)) {
    if (!allowed.has(key) || typeof value !== 'string') {
      fail(event, 400, 'VALIDATION_ERROR', 'Filter distribusi tidak valid.', [{ field: key, code: 'INVALID_VALUE' }])
    }
  }

  let page: number
  let pageSize: number
  try {
    page = parseDistributionPage(params.page, 1, 1000000)
    pageSize = parseDistributionPage(params.page_size, 25, 100)
  } catch (error) {
    if (error instanceof DistributionValidationError) fail(event, 400, 'VALIDATION_ERROR', 'Pagination tidak valid.')
    throw error
  }

  if (params.status && !DISTRIBUTION_STATUSES.includes(params.status as typeof DISTRIBUTION_STATUSES[number])) {
    fail(event, 400, 'VALIDATION_ERROR', 'Status distribusi tidak valid.')
  }
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  if (params.facility_id && !uuid.test(params.facility_id)) fail(event, 400, 'VALIDATION_ERROR', 'Fasilitas tidak valid.')
  if (params.from && !/^\d{4}-\d{2}-\d{2}$/.test(params.from)) fail(event, 400, 'VALIDATION_ERROR', 'Tanggal awal tidak valid.')
  if (params.to && !/^\d{4}-\d{2}-\d{2}$/.test(params.to)) fail(event, 400, 'VALIDATION_ERROR', 'Tanggal akhir tidak valid.')
  if (params.from && params.to && params.from > params.to) fail(event, 400, 'VALIDATION_ERROR', 'Rentang tanggal tidak valid.')
  const q = typeof params.q === 'string' ? params.q.trim() : ''
  if (q.length > 100 || (q && !/^[\p{L}\p{N} .+_/-]+$/u.test(q))) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kata pencarian tidak valid.')
  }
  const sort = typeof params.sort === 'string' ? params.sort : '-dispatch_date'
  const sortField = sort.startsWith('-') ? sort.slice(1) : sort
  if (!['dispatch_date', 'created_at'].includes(sortField)) fail(event, 400, 'VALIDATION_ERROR', 'Pengurutan tidak valid.')

  let request = createSupabaseServerClient(event).from('distributions')
    .select('id, batch_code, resi_number, carrier, facility_id, dispatch_date, estimated_delivery_date, actual_delivery_date, status, receiver_name, created_at, updated_at, facility:facilities(name, facility_code)', { count: 'exact' })
    .order(sortField, { ascending: !sort.startsWith('-'), nullsFirst: false })
    .order('id', { ascending: true })
    .range((page - 1) * pageSize, page * pageSize - 1)
  if (params.status) request = request.eq('status', params.status)
  if (params.facility_id) request = request.eq('facility_id', params.facility_id)
  if (params.from) request = request.gte('dispatch_date', params.from)
  if (params.to) request = request.lte('dispatch_date', params.to)
  if (q) request = request.or('batch_code.ilike.%' + q + '%,resi_number.ilike.%' + q + '%')

  const { data, error, count } = await request
  if (error) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Daftar distribusi tidak dapat dimuat.')
  const total = count ?? 0
  return {
    success: true,
    data: data || [],
    meta: { ...meta(event), pagination: { page, page_size: pageSize, total, total_pages: total === 0 ? 0 : Math.ceil(total / pageSize) } },
  }
})
