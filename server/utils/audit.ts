import { getHeader } from 'h3'
import type { H3Event } from 'h3'
import { getRequestId, isValidRequestId } from './auth-contract'
import { getRateLimitHmacSecret, getTrustedClientIp, hashRateLimitKey } from './rate-limit'

export type AuthAuditEvent = 'LOGIN' | 'LOGOUT' | 'PASSWORD_CHANGE' | 'MFA_ENROLLED' | 'LOGIN_FAILURE'
export type LoginFailureReason =
  | 'unknown_identifier'
  | 'inactive_account'
  | 'invalid_credentials'
  | 'identity_unresolved'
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

export function buildAuthAuditRow(
  identity: AuditIdentity,
  auditEvent: Exclude<AuthAuditEvent, 'LOGIN_FAILURE'>,
  requestIdOrUserAgent: string | null = null,
  userAgent: string | null = null,
  ipAddress: string | null = null,
) {
  const requestId = isValidRequestId(requestIdOrUserAgent) ? requestIdOrUserAgent : null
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

export async function buildLoginFailureAuditRow(
  event: H3Event,
  identifier: string,
  reason: LoginFailureReason,
) {
  const secret = getRateLimitHmacSecret(event)
  if (!secret) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication audit fingerprint key is not configured',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }

  const normalizedIdentifier = identifier.trim().toLowerCase()
  const fingerprint = await hashRateLimitKey(
    `auth-login-failure:identifier:${normalizedIdentifier}`,
    secret,
  )

  return {
    user_id: null,
    actor_type: 'SYSTEM' as const,
    action: 'LOGIN' as const,
    table_name: 'auth',
    record_id: null,
    before_data: null,
    after_data: {
      event: 'LOGIN_FAILURE',
      reason,
      identifier_fingerprint: fingerprint,
    },
    request_id: getRequestId(event),
    ip_address: getTrustedClientIp(event) || null,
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
    buildAuthAuditRow(
      identity,
      auditEvent,
      getRequestId(event),
      getHeader(event, 'user-agent') || null,
      getTrustedClientIp(event) || null,
    ),
  )

  if (error) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication audit service is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }
}

export async function writeLoginFailureAuditEvent(
  event: H3Event,
  identifier: string,
  reason: LoginFailureReason,
): Promise<void> {
  const admin = createSupabaseServiceClient(event)
  const row = await buildLoginFailureAuditRow(event, identifier, reason)
  const { error } = await admin.from('audit_log').insert(row)
  if (error) {
    throw createError({
      statusCode: 503,
      statusMessage: 'Authentication audit service is unavailable',
      data: { code: 'DEPENDENCY_UNAVAILABLE' },
    })
  }
}
