import type { H3Event } from 'h3'
import type { AppIdentity } from './identity'
import { createSupabaseServiceClient } from './supabase'

const OPERATION_KEY_PATTERN = /^[a-z][a-z0-9]*([._:-][a-z0-9]+)*$/
const IDEMPOTENCY_KEY_PATTERN = /^[A-Za-z0-9._~-]{8,64}$/
const FAILURE_CODE_PATTERN = /^[A-Z0-9_]{1,64}$/
const MAX_RESPONSE_BYTES = 65_536

type JsonPrimitive = string | number | boolean | null
export type JsonValue = JsonPrimitive | JsonValue[] | { [key: string]: JsonValue }

export type IdempotencyClaim = {
  status: 'CLAIMED'
  recordId: string
  claimToken: string
  leaseExpiresAt: string
  expiresAt: string
}
export type IdempotencyReplay = {
  status: 'REPLAY'
  recordId: string
  responseStatus: number
  responseBody: JsonValue
  completedAt: string
}
export type IdempotencyConflict = { status: 'CONFLICT'; recordId: string }
export type IdempotencyInProgress = { status: 'IN_PROGRESS'; recordId: string; retryAfterSeconds: number }
export type IdempotencyReconciliationRequired = { status: 'RECONCILIATION_REQUIRED'; recordId: string; failureCode: string | null }
export type IdempotencyDecision =
  | IdempotencyClaim
  | IdempotencyReplay
  | IdempotencyConflict
  | IdempotencyInProgress
  | IdempotencyReconciliationRequired

export class IdempotencyStoreError extends Error {
  readonly code = 'IDEMPOTENCY_STORE_UNAVAILABLE'
  constructor() {
    super('The durable idempotency store is unavailable.')
    this.name = 'IdempotencyStoreError'
  }
}

function invalidInput(message: string): never {
  throw new TypeError(message)
}

export function validateOperationKey(value: unknown): string {
  if (typeof value !== 'string' || value.length > 128 || !OPERATION_KEY_PATTERN.test(value)) {
    return invalidInput('Operation key must be a stable lowercase identifier of at most 128 characters.')
  }
  return value
}

export function validateIdempotencyKey(value: unknown): string {
  if (typeof value !== 'string' || !IDEMPOTENCY_KEY_PATTERN.test(value)) {
    return invalidInput('Idempotency-Key must contain 8-64 safe ASCII characters.')
  }
  return value
}

export function canonicalizeJson(value: unknown): string {
  const ancestors = new WeakSet<object>()

  function normalize(current: unknown): JsonValue {
    if (current === null || typeof current === 'string' || typeof current === 'boolean') return current
    if (typeof current === 'number') {
      if (!Number.isFinite(current)) invalidInput('Idempotency payload contains a non-finite number.')
      return current
    }
    if (typeof current !== 'object') return invalidInput('Idempotency payload must contain JSON-compatible values only.')
    if (ancestors.has(current)) return invalidInput('Idempotency payload must not contain circular references.')

    ancestors.add(current)
    try {
      if (Array.isArray(current)) return current.map(item => normalize(item))
      const prototype = Object.getPrototypeOf(current)
      if (prototype !== Object.prototype && prototype !== null) {
        return invalidInput('Idempotency payload must contain plain JSON objects only.')
      }
      const result: Record<string, JsonValue> = {}
      for (const key of Object.keys(current).sort()) {
        const item = (current as Record<string, unknown>)[key]
        if (item === undefined) return invalidInput('Idempotency payload must not contain undefined values.')
        result[key] = normalize(item)
      }
      return result
    } finally {
      ancestors.delete(current)
    }
  }

  return JSON.stringify(normalize(value))
}

export async function hashIdempotencyPayload(value: unknown): Promise<string> {
  const canonical = canonicalizeJson(value)
  const digest = await globalThis.crypto.subtle.digest('SHA-256', new TextEncoder().encode(canonical))
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('')
}

function asObject(value: unknown): Record<string, unknown> {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) throw new IdempotencyStoreError()
  return value as Record<string, unknown>
}

function requiredString(row: Record<string, unknown>, key: string): string {
  const value = row[key]
  if (typeof value !== 'string' || value.length === 0) throw new IdempotencyStoreError()
  return value
}

function rpcError(error: unknown): never {
  // Never surface raw PostgREST messages, SQL text, or request values.
  void error
  throw new IdempotencyStoreError()
}

/**
 * Reserve an operation after requireIdentity() has established the actor.
 * The actor id is never accepted from the HTTP body.
 */
export async function claimIdempotency(
  event: H3Event,
  identity: Pick<AppIdentity, 'id'>,
  operationKeyInput: string,
  idempotencyKeyInput: string,
  requestPayload: unknown,
): Promise<IdempotencyDecision> {
  const actorUserId = identity?.id
  if (typeof actorUserId !== 'string' || !actorUserId) return invalidInput('An authenticated application identity is required.')

  const operationKey = validateOperationKey(operationKeyInput)
  const idempotencyKey = validateIdempotencyKey(idempotencyKeyInput)
  const requestHash = await hashIdempotencyPayload(requestPayload)
  const { data, error } = await createSupabaseServiceClient(event).rpc('claim_api_idempotency_key', {
    p_actor_user_id: actorUserId,
    p_operation_key: operationKey,
    p_idempotency_key: idempotencyKey,
    p_request_hash: requestHash,
  })
  if (error) rpcError(error)

  const row = asObject(data)
  const status = requiredString(row, 'status')
  const recordId = requiredString(row, 'record_id')

  switch (status) {
    case 'CLAIMED':
      return {
        status,
        recordId,
        claimToken: requiredString(row, 'claim_token'),
        leaseExpiresAt: requiredString(row, 'lease_expires_at'),
        expiresAt: requiredString(row, 'expires_at'),
      }
    case 'REPLAY': {
      const responseStatus = row.response_status
      const completedAt = row.completed_at
      if (!Number.isInteger(responseStatus) || typeof completedAt !== 'string' || !Object.hasOwn(row, 'response_body')) {
        throw new IdempotencyStoreError()
      }
      return {
        status,
        recordId,
        responseStatus: responseStatus as number,
        responseBody: row.response_body as JsonValue,
        completedAt,
      }
    }
    case 'CONFLICT':
      return { status, recordId }
    case 'IN_PROGRESS': {
      const retryAfterSeconds = row.retry_after_seconds
      if (!Number.isInteger(retryAfterSeconds) || (retryAfterSeconds as number) < 1) throw new IdempotencyStoreError()
      return { status, recordId, retryAfterSeconds: retryAfterSeconds as number }
    }
    case 'RECONCILIATION_REQUIRED':
      return {
        status,
        recordId,
        failureCode: typeof row.failure_code === 'string' ? row.failure_code : null,
      }
    default:
      throw new IdempotencyStoreError()
  }
}

/** Store only a safe, non-sensitive response DTO, never Auth/session tokens. */
export async function completeIdempotency(
  event: H3Event,
  claim: IdempotencyClaim,
  responseStatus: number,
  responseBody: unknown,
): Promise<void> {
  if (!claim || claim.status !== 'CLAIMED' || !Number.isInteger(responseStatus) || responseStatus < 200 || responseStatus > 299) {
    return invalidInput('A valid claim and successful HTTP response status are required.')
  }

  const normalizedBody = JSON.parse(canonicalizeJson(responseBody)) as JsonValue
  const bodyBytes = new TextEncoder().encode(JSON.stringify(normalizedBody)).byteLength
  if (bodyBytes > MAX_RESPONSE_BYTES) return invalidInput('Idempotency response exceeds the 64 KiB storage limit.')

  const { error } = await createSupabaseServiceClient(event).rpc('complete_api_idempotency_key', {
    p_record_id: claim.recordId,
    p_claim_token: claim.claimToken,
    p_response_status: responseStatus,
    p_response_body: normalizedBody,
  })
  if (error) rpcError(error)
}

/**
 * safeToRetry may be true only when the caller can prove no side effect began.
 * Unknown external outcomes must be retained for manual reconciliation.
 */
export async function releaseIdempotency(
  event: H3Event,
  claim: IdempotencyClaim,
  safeToRetry: boolean,
  failureCode: string,
): Promise<'RETRYABLE' | 'RECONCILIATION_REQUIRED'> {
  if (!claim || claim.status !== 'CLAIMED' || typeof safeToRetry !== 'boolean' || !FAILURE_CODE_PATTERN.test(failureCode)) {
    return invalidInput('A valid claim, retry decision and failure code are required.')
  }

  const { data, error } = await createSupabaseServiceClient(event).rpc('release_api_idempotency_key', {
    p_record_id: claim.recordId,
    p_claim_token: claim.claimToken,
    p_safe_to_retry: safeToRetry,
    p_failure_code: failureCode,
  })
  if (error) rpcError(error)

  const result = asObject(data)
  const status = requiredString(result, 'status')
  if (status !== 'RETRYABLE' && status !== 'RECONCILIATION_REQUIRED') throw new IdempotencyStoreError()
  return status
}
