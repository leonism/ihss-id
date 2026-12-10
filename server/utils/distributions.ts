export const DISTRIBUTION_STATUSES = ['ON_DELIVERY', 'SELESAI'] as const
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const DATE = /^\d{4}-\d{2}-\d{2}$/

export class DistributionValidationError extends Error {
  constructor(readonly field: string, message: string) {
    super(message)
    this.name = 'DistributionValidationError'
  }
}

function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new DistributionValidationError('body', 'must be an object')
  }
  return value as Record<string, unknown>
}

function text(value: unknown, field: string, min: number, max: number, pattern?: RegExp): string {
  if (typeof value !== 'string') throw new DistributionValidationError(field, 'must be a string')
  const result = value.trim()
  if (result.length < min || result.length > max || (pattern && !pattern.test(result))) {
    throw new DistributionValidationError(field, 'has an invalid value')
  }
  return result
}

function optionalText(value: unknown, field: string, max: number): string | null {
  if (value === undefined || value === null || value === '') return null
  return text(value, field, 1, max)
}

function uuid(value: unknown, field: string): string {
  if (typeof value !== 'string' || !UUID.test(value)) throw new DistributionValidationError(field, 'must be a UUID')
  return value.toLowerCase()
}

export function parseDistributionDate(value: unknown, field: string): string {
  if (typeof value !== 'string' || !DATE.test(value)) {
    throw new DistributionValidationError(field, 'must use YYYY-MM-DD')
  }
  const parsed = new Date(value + 'T00:00:00.000Z')
  if (Number.isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== value) {
    throw new DistributionValidationError(field, 'must be a real calendar date')
  }
  return value
}

function rejectUnknown(body: Record<string, unknown>, allowed: Set<string>) {
  for (const key of Object.keys(body)) {
    if (!allowed.has(key)) throw new DistributionValidationError(key, 'is not an accepted field')
  }
}

export type DistributionCreateInput = {
  batch_code: string
  resi_number: string
  carrier: string | null
  facility_id: string
  dispatch_date: string
  estimated_delivery_date: string | null
  equipment_ids: string[]
}

export function parseDistributionCreate(value: unknown): DistributionCreateInput {
  const body = object(value)
  rejectUnknown(body, new Set([
    'batch_code', 'resi_number', 'carrier', 'facility_id',
    'dispatch_date', 'estimated_delivery_date', 'equipment_ids',
  ]))
  const batchCode = text(body.batch_code, 'batch_code', 2, 50, /^[A-Za-z0-9][A-Za-z0-9._/-]*$/)
  const resiNumber = text(body.resi_number, 'resi_number', 1, 100)
  const carrier = optionalText(body.carrier, 'carrier', 100)
  const facilityId = uuid(body.facility_id, 'facility_id')
  const dispatchDate = parseDistributionDate(body.dispatch_date, 'dispatch_date')
  const estimatedDate = body.estimated_delivery_date === undefined || body.estimated_delivery_date === null || body.estimated_delivery_date === ''
    ? null
    : parseDistributionDate(body.estimated_delivery_date, 'estimated_delivery_date')
  if (estimatedDate && estimatedDate < dispatchDate) {
    throw new DistributionValidationError('estimated_delivery_date', 'must not precede dispatch_date')
  }
  if (!Array.isArray(body.equipment_ids) || body.equipment_ids.length < 1 || body.equipment_ids.length > 100) {
    throw new DistributionValidationError('equipment_ids', 'must contain 1-100 equipment IDs')
  }
  const equipmentIds = body.equipment_ids.map((item, index) => uuid(item, 'equipment_ids.' + index))
  if (new Set(equipmentIds).size !== equipmentIds.length) {
    throw new DistributionValidationError('equipment_ids', 'must not contain duplicates')
  }
  return {
    batch_code: batchCode,
    resi_number: resiNumber,
    carrier,
    facility_id: facilityId,
    dispatch_date: dispatchDate,
    estimated_delivery_date: estimatedDate,
    equipment_ids: equipmentIds,
  }
}

export type DistributionPatchInput = {
  resi_number?: string
  carrier?: string | null
  estimated_delivery_date?: string | null
}

export function parseDistributionPatch(value: unknown): DistributionPatchInput {
  const body = object(value)
  rejectUnknown(body, new Set(['resi_number', 'carrier', 'estimated_delivery_date']))
  const result: DistributionPatchInput = {}
  if (Object.hasOwn(body, 'resi_number')) result.resi_number = text(body.resi_number, 'resi_number', 1, 100)
  if (Object.hasOwn(body, 'carrier')) result.carrier = optionalText(body.carrier, 'carrier', 100)
  if (Object.hasOwn(body, 'estimated_delivery_date')) {
    result.estimated_delivery_date = body.estimated_delivery_date === null || body.estimated_delivery_date === ''
      ? null
      : parseDistributionDate(body.estimated_delivery_date, 'estimated_delivery_date')
  }
  if (Object.keys(result).length === 0) throw new DistributionValidationError('body', 'must contain an editable field')
  return result
}

export type DistributionReceiptInput = {
  actual_delivery_date: string
  receiver_name: string
  receiver_jabatan: string
  receiver_phone: string
  receiver_email: string | null
  receiver_notes: string | null
  receipt_file_id: string
}

export function parseDistributionReceipt(value: unknown): DistributionReceiptInput {
  const body = object(value)
  rejectUnknown(body, new Set([
    'actual_delivery_date', 'receiver_name', 'receiver_jabatan',
    'receiver_phone', 'receiver_email', 'receiver_notes', 'receipt_file_id',
  ]))
  const actualDate = parseDistributionDate(body.actual_delivery_date, 'actual_delivery_date')
  const receiverName = text(body.receiver_name, 'receiver_name', 2, 200)
  const receiverJabatan = text(body.receiver_jabatan, 'receiver_jabatan', 2, 100)
  const receiverPhone = text(body.receiver_phone, 'receiver_phone', 6, 20, /^[0-9+(). -]+$/)
  const receiverEmail = optionalText(body.receiver_email, 'receiver_email', 200)
  if (receiverEmail && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(receiverEmail)) {
    throw new DistributionValidationError('receiver_email', 'must be a valid email address')
  }
  const receiverNotes = optionalText(body.receiver_notes, 'receiver_notes', 2000)
  const receiptFileId = uuid(body.receipt_file_id, 'receipt_file_id')
  return {
    actual_delivery_date: actualDate,
    receiver_name: receiverName,
    receiver_jabatan: receiverJabatan,
    receiver_phone: receiverPhone,
    receiver_email: receiverEmail,
    receiver_notes: receiverNotes,
    receipt_file_id: receiptFileId,
  }
}

export function parseDistributionPage(value: unknown, fallback: number, max: number): number {
  if (value === undefined || value === null || value === '') return fallback
  const parsed = Number(value)
  if (!Number.isSafeInteger(parsed) || parsed < 1 || parsed > max) {
    throw new DistributionValidationError('pagination', 'must be a positive bounded integer')
  }
  return parsed
}

export function isDistributionUuid(value: string): boolean {
  return UUID.test(value)
}

export function distributionEtag(updatedAt: string): string {
  return '"' + updatedAt + '"'
}

export function mapDistributionError(error: unknown): string {
  const value = error && typeof error === 'object'
    ? error as { message?: unknown; code?: unknown }
    : {}
  const message = typeof value.message === 'string' ? value.message : ''
  const code = typeof value.code === 'string' ? value.code : ''
  if (code === '42501' || message.includes('FORBIDDEN')) return 'FORBIDDEN'
  if (code === 'P0002' || message.includes('NOT_FOUND')) return 'NOT_FOUND'
  if (code === '40001' || message.includes('STALE')) return 'CONFLICT'
  if (message.includes('ALREADY_CONFIRMED') || message.includes('NOT_EDITABLE')) return 'INVALID_TRANSITION'
  if (code === '23505' || message.includes('23505')) return 'DUPLICATE_RECORD'
  if (code === '23514' || code === '22023' || code === '23503'
    || message.includes('EQUIPMENT_NOT_ELIGIBLE') || message.includes('EQUIPMENT_STATE_MISMATCH')
    || message.includes('FACILITY_INVALID') || message.includes('DATE_INVALID')
    || message.includes('RECEIPT_INCOMPLETE') || message.includes('FILE_INVALID')
    || message.includes('INPUT_INVALID') || message.includes('UPDATE_INVALID')) return 'BUSINESS_RULE_VIOLATION'
  return 'DEPENDENCY_UNAVAILABLE'
}
