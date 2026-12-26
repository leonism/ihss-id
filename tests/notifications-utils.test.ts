import { describe, expect, it } from 'vitest'
import {
  isNotificationType,
  NotificationValidationError,
  notificationReferenceHref,
  parseNotificationPage,
  parseNotificationReadFilter,
} from '../server/utils/notifications'

describe('notification contract helpers', () => {
  it('parses bounded pagination with defaults', () => {
    expect(parseNotificationPage(undefined, 1, 100)).toBe(1)
    expect(parseNotificationPage('25', 1, 100)).toBe(25)
    expect(() => parseNotificationPage('0', 1, 100)).toThrow(NotificationValidationError)
    expect(() => parseNotificationPage('1.5', 1, 100)).toThrow(NotificationValidationError)
    expect(() => parseNotificationPage('101', 1, 100)).toThrow(NotificationValidationError)
  })

  it('parses only explicit read filters', () => {
    expect(parseNotificationReadFilter(undefined)).toBeUndefined()
    expect(parseNotificationReadFilter('true')).toBe(true)
    expect(parseNotificationReadFilter('false')).toBe(false)
    expect(() => parseNotificationReadFilter('yes')).toThrow(NotificationValidationError)
  })

  it('recognizes canonical notification types including PM completion', () => {
    expect(isNotificationType('TICKET_CREATED')).toBe(true)
    expect(isNotificationType('PM_COMPLETED')).toBe(true)
    expect(isNotificationType('UNKNOWN')).toBe(false)
    expect(isNotificationType(null)).toBe(false)
  })

  it('maps only supported resource references with UUID identifiers', () => {
    const id = 'b0000000-0000-0000-0000-000000000001'
    expect(notificationReferenceHref('TICKET', id)).toBe('/tickets/' + id)
    expect(notificationReferenceHref('PM', id)).toBe('/maintenance/' + id)
    expect(notificationReferenceHref('DISTRIBUTION', id)).toBe('/distributions/' + id)
    expect(notificationReferenceHref('UNKNOWN', id)).toBeNull()
    expect(notificationReferenceHref('TICKET', 'not-a-uuid')).toBeNull()
  })
})
