import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import {
  DistributionValidationError,
  DISTRIBUTION_STATUSES,
  parseDistributionDate,
  parseDistributionPage,
} from '../../../utils/distributions'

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

  const status = typeof params.status === 'string' ? params.status : undefined
  const facilityId = typeof params.facility_id === 'string' ? params.facility_id : undefined
  const fromValue = typeof params.from === 'string' ? params.from : undefined
  const toValue = typeof params.to === 'string' ? params.to : undefined
  const q = typeof params.q === 'string' ? params.q.trim() : ''
  const sort = typeof params.sort === 'string' ? params.sort : '-dispatch_date'

  let page: number
  let pageSize: number
  try {
    page = parseDistributionPage(params.page, 1, 1000000)
    pageSize = parseDistributionPage(params.page_size, 25, 100)
  } catch (error) {
    if (error instanceof DistributionValidationError) fail(event, 400, 'VALIDATION_ERROR', 'Pagination tidak valid.')
    throw error
  }

  if (status && !DISTRIBUTION_STATUSES.includes(status as typeof DISTRIBUTION_STATUSES[number])) {
    fail(event, 400, 'VALIDATION_ERROR', 'Status distribusi tidak valid.')
  }
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
  if (facilityId && !uuid.test(facilityId)) fail(event, 400, 'VALIDATION_ERROR', 'Fasilitas tidak valid.')
  let from: string | undefined
  let to: string | undefined
  try {
    if (fromValue) from = parseDistributionDate(fromValue, 'from')
    if (toValue) to = parseDistributionDate(toValue, 'to')
  } catch (error) {
    if (error instanceof DistributionValidationError) fail(event, 400, 'VALIDATION_ERROR', 'Rentang tanggal tidak valid.')
    throw error
  }
  if (from && to && from > to) fail(event, 400, 'VALIDATION_ERROR', 'Rentang tanggal tidak valid.')
  if (q.length > 100 || (q && !/^[\p{L}\p{N} .+_/-]+$/u.test(q))) {
    fail(event, 400, 'VALIDATION_ERROR', 'Kata pencarian tidak valid.')
  }

  const sortField = sort.startsWith('-') ? sort.slice(1) : sort
  if (!['dispatch_date', 'created_at'].includes(sortField)) fail(event, 400, 'VALIDATION_ERROR', 'Pengurutan tidak valid.')

  let request = createSupabaseServerClient(event).from('distributions')
    .select('id, batch_code, resi_number, carrier, facility_id, dispatch_date, estimated_delivery_date, actual_delivery_date, status, receiver_name, created_at, updated_at, facility:facilities(name, facility_code)', { count: 'exact' })
    .order(sortField, { ascending: !sort.startsWith('-'), nullsFirst: false })
    .order('id', { ascending: true })
    .range((page - 1) * pageSize, page * pageSize - 1)
  if (status) request = request.eq('status', status)
  if (facilityId) request = request.eq('facility_id', facilityId)
  if (from) request = request.gte('dispatch_date', from)
  if (to) request = request.lte('dispatch_date', to)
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
