export const NOTIFICATION_TYPES = [
  'PM_DUE',
  'PM_COMPLETED',
  'TICKET_CREATED',
  'TICKET_RESPONDED',
  'TICKET_RESOLVED',
  'SLA_BREACH',
  'DELIVERY_ARRIVED',
  'HANDOVER_COMPLETE',
] as const

export type NotificationType = typeof NOTIFICATION_TYPES[number]

const NOTIFICATION_TYPE_SET = new Set<string>(NOTIFICATION_TYPES)
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export class NotificationValidationError extends Error {
  constructor(message: string) {
    super(message)
    this.name = 'NotificationValidationError'
  }
}

export function isNotificationType(value: unknown): value is NotificationType {
  return typeof value === 'string' && NOTIFICATION_TYPE_SET.has(value)
}

export function parseNotificationPage(value: unknown, fallback: number, max: number): number {
  if (value === undefined || value === null || value === '') return fallback
  if (typeof value === 'string' && !/^\d+$/.test(value)) {
    throw new NotificationValidationError('Pagination not valid.')
  }
  const parsed = Number(value)
  if (!Number.isInteger(parsed) || parsed < 1 || parsed > max) {
    throw new NotificationValidationError('Pagination not valid.')
  }
  return parsed
}

export function parseNotificationReadFilter(value: unknown): boolean | undefined {
  if (value === undefined) return undefined
  if (value === 'true') return true
  if (value === 'false') return false
  throw new NotificationValidationError('Read filter not valid.')
}

export function notificationReferenceHref(referenceType: unknown, referenceId: unknown): string | null {
  if (typeof referenceType !== 'string' || typeof referenceId !== 'string' || !UUID.test(referenceId)) return null
  const routes: Record<string, string> = {
    TICKET: '/tickets/',
    PM: '/maintenance/',
    DISTRIBUTION: '/distributions/',
    HANDOVER: '/handovers/',
    TRAINING: '/trainings/',
    UJI_FUNGSI: '/functional-tests/',
  }
  const route = routes[referenceType]
  return route ? route + referenceId : null
}
