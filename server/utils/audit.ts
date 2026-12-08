import type { H3Event } from 'h3'

export type AuthAuditEvent = 'LOGIN' | 'LOGOUT' | 'PASSWORD_CHANGE' | 'MFA_ENROLLED'
type AuditIdentity = { id: string }

const ACTION_BY_EVENT: Record<AuthAuditEvent, 'LOGIN' | 'UPDATE'> = {
  LOGIN: 'LOGIN',
  LOGOUT: 'LOGIN',
  PASSWORD_CHANGE: 'UPDATE',
  MFA_ENROLLED: 'UPDATE',
}

export function shouldRecordMfaEnrollment(previousFactorStatus: string): boolean {
  return previousFactorStatus !== 'verified'
}

export function buildAuthAuditRow(identity: AuditIdentity, auditEvent: AuthAuditEvent, userAgent: string | null = null) {
  return {
    user_id: identity.id,
    actor_type: 'USER' as const,
    action: ACTION_BY_EVENT[auditEvent],
    table_name: 'auth',
    record_id: identity.id,
    before_data: null,
    after_data: { event: auditEvent },
    request_id: null,
    ip_address: null,
    user_agent: userAgent,
  }
}

/**
 * Write a logical auth event only when its application user subject exists.
 * Anonymous failures without a subject are not fabricated because the current
 * audit schema requires a non-null record_id.
 */
export async function writeAuthAuditEvent(
  event: H3Event,
  identity: AuditIdentity,
  auditEvent: AuthAuditEvent,
): Promise<void> {
  const admin = createSupabaseServiceClient(event)
  const { error } = await admin.from('audit_log').insert(
    buildAuthAuditRow(identity, auditEvent, getHeader(event, 'user-agent') || null),
  )

  if (error) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication audit service is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }
}
