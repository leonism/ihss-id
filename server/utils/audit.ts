import type { H3Event } from 'h3'
import { createHmac } from 'node:crypto'
import { getRequestId } from './auth-contract'

export type AuthAuditEvent = 'LOGIN' | 'LOGOUT' | 'PASSWORD_CHANGE' | 'MFA_ENROLLED' | 'LOGIN_FAILURE'
type AuditIdentity = { id: string }

const ACTION_BY_EVENT: Record<AuthAuditEvent, 'LOGIN' | 'UPDATE'> = {
  LOGIN: 'LOGIN',
  LOGOUT: 'LOGIN',
  PASSWORD_CHANGE: 'UPDATE',
  MFA_ENROLLED: 'UPDATE',
  LOGIN_FAILURE: 'LOGIN',
}

export function shouldRecordMfaEnrollment(previousFactorStatus: string): boolean {
  return previousFactorStatus !== 'verified'
}

function trustedClientIp(event: H3Event): string | null {
  // Cloudflare/Nitro trusted request IP. Do not trust arbitrary forwarded headers directly.
  return getRequestIP(event) || null
}

function identifierFingerprint(event: H3Event, identifier: string): string | null {
  const secret = String(useRuntimeConfig(event).ihssRateLimitHmacSecret || '')
  if (!secret || !identifier) return null
  return createHmac('sha256', secret).update(identifier.trim().toLowerCase()).digest('hex')
}

export function buildAuthAuditRow(identity: AuditIdentity, auditEvent: Exclude<AuthAuditEvent, 'LOGIN_FAILURE'>, requestIdOrUserAgent: string | null = null, userAgent: string | null = null, ipAddress: string | null = null) {
  const requestId = requestIdOrUserAgent && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestIdOrUserAgent) ? requestIdOrUserAgent : null
  const ua = requestId ? userAgent : requestIdOrUserAgent
  return {
    user_id: identity.id,
    actor_type: 'USER' as const,
    action: ACTION_BY_EVENT[auditEvent],
    table_name: 'auth',
    record_id: identity.id,
    before_data: null,
    after_data: { event: auditEvent },
    request_id: requestId,
    ip_address: ipAddress,
    user_agent: ua,
  }
}

export function buildLoginFailureAuditRow(event: H3Event, identifier: string, reason: string) {
  return {
    user_id: null,
    actor_type: 'SYSTEM' as const,
    action: 'LOGIN' as const,
    table_name: 'auth',
    record_id: null,
    before_data: null,
    after_data: { event: 'LOGIN_FAILURE', reason, identifier_fingerprint: identifierFingerprint(event, identifier) },
    request_id: getRequestId(event),
    ip_address: trustedClientIp(event),
    user_agent: getHeader(event, 'user-agent') || null,
  }
}

export async function writeAuthAuditEvent(
  event: H3Event,
  identity: AuditIdentity,
  auditEvent: Exclude<AuthAuditEvent, 'LOGIN_FAILURE'>,
): Promise<void> {
  const admin = createSupabaseServiceClient(event)
  const { error } = await admin.from('audit_log').insert(
    buildAuthAuditRow(identity, auditEvent, getRequestId(event), getHeader(event, 'user-agent') || null, trustedClientIp(event)),
  )

  if (error) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication audit service is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }
}

export async function writeLoginFailureAuditEvent(event: H3Event, identifier: string, reason: string): Promise<void> {
  const admin = createSupabaseServiceClient(event)
  const { error } = await admin.from('audit_log').insert(buildLoginFailureAuditRow(event, identifier, reason))
  if (error) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication audit service is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }
}
