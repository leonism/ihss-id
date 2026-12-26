export type MaintenanceChecklistResult = 'PASS' | 'FLAGGED' | 'NOT_APPLICABLE'
export type MaintenanceChecklistItem = {
  key: string
  label: string
  result: MaintenanceChecklistResult
  notes?: string
}
export type MaintenanceCompletionInput = {
  actual_date: string
  proof_file_id: string
  checklist: MaintenanceChecklistItem[]
  notes: string | null
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const DATE = /^\d{4}-\d{2}-\d{2}$/
const CHECKLIST_RESULTS = new Set<MaintenanceChecklistResult>(['PASS','FLAGGED','NOT_APPLICABLE'])

export class MaintenanceValidationError extends Error {
  constructor(message: string) {
    super(message)
    this.name = 'MaintenanceValidationError'
  }
}

export function isMaintenanceUuid(value: unknown): value is string {
  return typeof value === 'string' && UUID.test(value)
}

export function parseMaintenanceDate(value: unknown): string {
  if (typeof value !== 'string' || !DATE.test(value)) {
    throw new MaintenanceValidationError('Tanggal harus menggunakan format YYYY-MM-DD.')
  }
  const parsed = new Date(value + 'T00:00:00.000Z')
  if (!Number.isFinite(parsed.getTime()) || parsed.toISOString().slice(0,10) !== value) {
    throw new MaintenanceValidationError('Tanggal tidak valid.')
  }
  return value
}

export function parseMaintenancePage(value: unknown, fallback: number, max: number): number {
  if (value === undefined || value === null || value === '') return fallback
  if (typeof value === 'string' && !/^\d+$/.test(value)) {
    throw new MaintenanceValidationError('Pagination tidak valid.')
  }
  const parsed = Number(value)
  if (!Number.isInteger(parsed) || parsed < 1 || parsed > max) {
    throw new MaintenanceValidationError('Pagination tidak valid.')
  }
  return parsed
}

function parseChecklist(value: unknown): MaintenanceChecklistItem[] {
  if (!Array.isArray(value) || value.length < 1 || value.length > 100) {
    throw new MaintenanceValidationError('Checklist harus berisi 1 sampai 100 item.')
  }
  const seen = new Set<string>()
  return value.map((entry, index) => {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
      throw new MaintenanceValidationError(`Item checklist ${index + 1} tidak valid.`)
    }
    const item = entry as Record<string, unknown>
    const allowed = new Set(['key','label','result','notes'])
    if (Object.keys(item).some((key) => !allowed.has(key))) {
      throw new MaintenanceValidationError(`Item checklist ${index + 1} memiliki field yang tidak dikenal.`)
    }
    if (typeof item.key !== 'string' || !/^[A-Za-z0-9._-]{1,64}$/.test(item.key)) {
      throw new MaintenanceValidationError(`Kunci checklist ${index + 1} tidak valid.`)
    }
    if (seen.has(item.key)) throw new MaintenanceValidationError('Kunci checklist tidak boleh duplikat.')
    seen.add(item.key)
    if (typeof item.label !== 'string' || item.label.trim().length < 2 || item.label.trim().length > 250) {
      throw new MaintenanceValidationError(`Nama item checklist ${index + 1} tidak valid.`)
    }
    if (typeof item.result !== 'string' || !CHECKLIST_RESULTS.has(item.result as MaintenanceChecklistResult)) {
      throw new MaintenanceValidationError(`Hasil checklist ${index + 1} tidak valid.`)
    }
    let notes: string | undefined
    if (item.notes !== undefined) {
      if (typeof item.notes !== 'string' || item.notes.trim().length > 2000) {
        throw new MaintenanceValidationError(`Catatan checklist ${index + 1} tidak valid.`)
      }
      notes = item.notes.trim() || undefined
    }
    if (item.result === 'FLAGGED' && (!notes || notes.length < 2)) {
      throw new MaintenanceValidationError('Catatan wajib diisi untuk setiap item yang ditandai.')
    }
    return { key: item.key, label: item.label.trim(), result: item.result as MaintenanceChecklistResult, ...(notes ? { notes } : {}) }
  })
}

export function parseMaintenanceCompletion(input: unknown): MaintenanceCompletionInput {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    throw new MaintenanceValidationError('Body permintaan tidak valid.')
  }
  const body = input as Record<string, unknown>
  const allowed = new Set(['actual_date','proof_file_id','checklist','notes'])
  if (Object.keys(body).some((key) => !allowed.has(key))) {
    throw new MaintenanceValidationError('Body memiliki field yang tidak dikenal.')
  }
  if (!isMaintenanceUuid(body.proof_file_id)) {
    throw new MaintenanceValidationError('proof_file_id harus berupa UUID.')
  }
  let notes: string | null = null
  if (body.notes !== undefined && body.notes !== null) {
    if (typeof body.notes !== 'string' || body.notes.trim().length > 4000) {
      throw new MaintenanceValidationError('Catatan maksimal 4.000 karakter.')
    }
    notes = body.notes.trim() || null
  }
  return {
    actual_date: parseMaintenanceDate(body.actual_date),
    proof_file_id: body.proof_file_id,
    checklist: parseChecklist(body.checklist),
    notes,
  }
}

export function todayWibDate(now = new Date()): string {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Jakarta',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(now)
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]))
  return `${values.year}-${values.month}-${values.day}`
}
