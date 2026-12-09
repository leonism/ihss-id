export const EQUIPMENT_STATUSES = [
  'PENDING_DELIVERY', 'ON_DELIVERY', 'DELIVERED', 'INSTALLATION', 'FUNCTIONAL_TEST',
  'TRAINING', 'HANDOVER', 'ACTIVE', 'UNDER_MAINTENANCE', 'DOWNTIME', 'DECOMMISSIONED',
] as const

export const EQUIPMENT_TRANSITIONS: Record<string, readonly EquipmentStatus[]> = {
  PENDING_DELIVERY: ['ON_DELIVERY'],
  ON_DELIVERY: ['DELIVERED'],
  DELIVERED: ['INSTALLATION'],
  INSTALLATION: ['FUNCTIONAL_TEST'],
  FUNCTIONAL_TEST: ['TRAINING'],
  TRAINING: ['HANDOVER'],
  HANDOVER: ['ACTIVE'],
  ACTIVE: ['UNDER_MAINTENANCE', 'DOWNTIME', 'DECOMMISSIONED'],
  UNDER_MAINTENANCE: ['ACTIVE', 'DECOMMISSIONED'],
  DOWNTIME: ['ACTIVE', 'DECOMMISSIONED'],
  DECOMMISSIONED: [],
}

export const EQUIPMENT_REFERENCE_TYPES = [
  'DISTRIBUTION', 'FUNCTIONAL_TEST', 'TRAINING', 'HANDOVER', 'PM', 'TICKET',
] as const

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const DATE = /^\d{4}-\d{2}-\d{2}$/

export type EquipmentStatus = typeof EQUIPMENT_STATUSES[number]
export type EquipmentReferenceType = typeof EQUIPMENT_REFERENCE_TYPES[number]
export type EquipmentCreateInput = {
  product_code: string
  serial_number: string
  product_name: string
  category_id: string
  facility_id: string | null
  manufacturer: string | null
  manufacture_date: string | null
  warranty_expiry: string | null
  notes: string | null
}
export type EquipmentPatchInput = Partial<Pick<EquipmentCreateInput,
  'product_name' | 'manufacturer' | 'manufacture_date' | 'warranty_expiry' | 'category_id' | 'notes'>>
export type EquipmentStatusInput = {
  to_status: EquipmentStatus
  reason: string | null
  reference_type: EquipmentReferenceType | null
  reference_id: string | null
}

export class EquipmentValidationError extends Error {
  constructor(readonly field: string, message: string) {
    super(message)
    this.name = 'EquipmentValidationError'
  }
}

function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new EquipmentValidationError('body', 'must be an object')
  }
  return value as Record<string, unknown>
}

function requiredText(value: unknown, field: string, max: number): string {
  if (typeof value !== 'string') throw new EquipmentValidationError(field, 'must be a string')
  const result = value.trim()
  if (!result || result.length > max) throw new EquipmentValidationError(field, 'must contain 1-' + max + ' characters')
  return result
}

function optionalText(value: unknown, field: string, max: number): string | null {
  if (value === undefined || value === null) return null
  if (typeof value !== 'string') throw new EquipmentValidationError(field, 'must be a string or null')
  const result = value.trim()
  if (result.length > max) throw new EquipmentValidationError(field, 'must not exceed ' + max + ' characters')
  return result || null
}

function nullableUuid(value: unknown, field: string, required = false): string | null {
  if (value === undefined || value === null || value === '') {
    if (required) throw new EquipmentValidationError(field, 'is required')
    return null
  }
  if (typeof value !== 'string' || !UUID.test(value)) {
    throw new EquipmentValidationError(field, 'must be a valid UUID or null')
  }
  return value.toLowerCase()
}

function nullableDate(value: unknown, field: string): string | null {
  if (value === undefined || value === null || value === '') return null
  if (typeof value !== 'string' || !DATE.test(value)) {
    throw new EquipmentValidationError(field, 'must use YYYY-MM-DD')
  }
  const parsed = new Date(value + 'T00:00:00.000Z')
  if (Number.isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== value) {
    throw new EquipmentValidationError(field, 'must be a real calendar date')
  }
  return value
}

function rejectUnknown(body: Record<string, unknown>, allowed: Set<string>) {
  for (const key of Object.keys(body)) {
    if (!allowed.has(key)) throw new EquipmentValidationError(key, 'is not an editable equipment field')
  }
}

export function parseEquipmentCreate(value: unknown): EquipmentCreateInput {
  const body = object(value)
  const allowed = new Set([
    'product_code', 'serial_number', 'product_name', 'category_id', 'facility_id',
    'manufacturer', 'manufacture_date', 'warranty_expiry', 'notes',
  ])
  rejectUnknown(body, allowed)
  const manufactureDate = nullableDate(body.manufacture_date, 'manufacture_date')
  const warrantyExpiry = nullableDate(body.warranty_expiry, 'warranty_expiry')
  if (manufactureDate && warrantyExpiry && warrantyExpiry < manufactureDate) {
    throw new EquipmentValidationError('warranty_expiry', 'must not be before manufacture_date')
  }
  return {
    product_code: requiredText(body.product_code, 'product_code', 50),
    serial_number: requiredText(body.serial_number, 'serial_number', 100),
    product_name: requiredText(body.product_name, 'product_name', 200),
    category_id: nullableUuid(body.category_id, 'category_id', true)!,
    facility_id: nullableUuid(body.facility_id, 'facility_id'),
    manufacturer: optionalText(body.manufacturer, 'manufacturer', 100),
    manufacture_date: manufactureDate,
    warranty_expiry: warrantyExpiry,
    notes: optionalText(body.notes, 'notes', 5000),
  }
}

export function parseEquipmentPatch(value: unknown): EquipmentPatchInput {
  const body = object(value)
  const allowed = new Set(['product_name', 'manufacturer', 'manufacture_date', 'warranty_expiry', 'category_id', 'notes'])
  rejectUnknown(body, allowed)
  if (Object.keys(body).length === 0) throw new EquipmentValidationError('body', 'must include at least one editable field')

  const result: EquipmentPatchInput = {}
  if (Object.hasOwn(body, 'product_name')) result.product_name = requiredText(body.product_name, 'product_name', 200)
  if (Object.hasOwn(body, 'manufacturer')) result.manufacturer = optionalText(body.manufacturer, 'manufacturer', 100)
  if (Object.hasOwn(body, 'manufacture_date')) result.manufacture_date = nullableDate(body.manufacture_date, 'manufacture_date')
  if (Object.hasOwn(body, 'warranty_expiry')) result.warranty_expiry = nullableDate(body.warranty_expiry, 'warranty_expiry')
  if (Object.hasOwn(body, 'category_id')) result.category_id = nullableUuid(body.category_id, 'category_id', true)!
  if (Object.hasOwn(body, 'notes')) result.notes = optionalText(body.notes, 'notes', 5000)

  return result
}

export function parseEquipmentStatusInput(value: unknown): EquipmentStatusInput {
  const body = object(value)
  rejectUnknown(body, new Set(['to_status', 'reason', 'reference_type', 'reference_id']))
  if (typeof body.to_status !== 'string' || !EQUIPMENT_STATUSES.includes(body.to_status as EquipmentStatus)) {
    throw new EquipmentValidationError('to_status', 'must be a supported equipment status')
  }
  const reason = optionalText(body.reason, 'reason', 500)
  const referenceType = body.reference_type === undefined || body.reference_type === null || body.reference_type === ''
    ? null
    : body.reference_type
  if (referenceType !== null && (typeof referenceType !== 'string' || !EQUIPMENT_REFERENCE_TYPES.includes(referenceType as EquipmentReferenceType))) {
    throw new EquipmentValidationError('reference_type', 'must be a supported reference type')
  }
  const referenceId = nullableUuid(body.reference_id, 'reference_id')
  if ((referenceType === null) !== (referenceId === null)) {
    throw new EquipmentValidationError('reference_id', 'reference_type and reference_id must be supplied together')
  }
  return {
    to_status: body.to_status as EquipmentStatus,
    reason,
    reference_type: referenceType as EquipmentReferenceType | null,
    reference_id: referenceId,
  }
}

export function equipmentEtag(updatedAt: string): string {
  return '"' + updatedAt + '"'
}

export function isEquipmentUuid(value: string): boolean {
  return UUID.test(value)
}

export function parseEquipmentPage(value: unknown, fallback: number, maximum: number): number {
  const raw = value === undefined ? String(fallback) : value
  if (typeof raw !== 'string' || !/^[1-9]\d*$/.test(raw) || !Number.isSafeInteger(Number(raw)) || Number(raw) > maximum) {
    throw new EquipmentValidationError('pagination', 'must be a positive bounded integer')
  }
  return Number(raw)
}

export function mapEquipmentTransitionError(error: unknown): 'FORBIDDEN' | 'INVALID_TRANSITION' | 'LIFECYCLE_GATE' | 'BUSINESS_RULE_VIOLATION' | 'DEPENDENCY_UNAVAILABLE' {
  const candidate = (error || {}) as { code?: string; message?: string }
  if (candidate.code === '42501') return 'FORBIDDEN'
  const message = candidate.message || ''
  if (message.includes('INVALID_EQUIPMENT_TRANSITION')) return 'INVALID_TRANSITION'
  if (message.includes('LIFECYCLE_GATE')) return 'LIFECYCLE_GATE'
  if (message.includes('TRANSITION_REASON_REQUIRED') || message.includes('INVALID_EQUIPMENT_REFERENCE')) return 'BUSINESS_RULE_VIOLATION'
  return 'DEPENDENCY_UNAVAILABLE'
}
