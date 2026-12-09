import type { H3Event } from 'h3'
import { getRequestId } from './auth-contract'

export type StructuredLogLevel = 'info' | 'warn' | 'error'

export type StructuredLogAttributes = {
  module?: string
  operation?: string
  error_code?: string
  actor_type?: 'USER' | 'SYSTEM' | 'ANON'
  resource_type?: string
  status_code?: number
  duration_ms?: number
  success?: boolean
}

export type StructuredLogEntry = {
  timestamp: string
  level: StructuredLogLevel
  event: string
  request_id: string
  environment: string
} & StructuredLogAttributes

const SAFE_IDENTIFIER = /^[a-z][a-z0-9_.:-]{0,63}$/
const SAFE_ERROR_CODE = /^[A-Z][A-Z0-9_]{0,63}$/
const ALLOWED_ACTOR_TYPES = new Set(['USER', 'SYSTEM', 'ANON'])

function safeIdentifier(value: unknown): string | undefined {
  if (typeof value !== 'string') return undefined
  const normalized = value.toLowerCase()
  return SAFE_IDENTIFIER.test(normalized) ? normalized : undefined
}

/**
 * Build a structured log record from an explicit allowlist.
 * Never copy arbitrary request bodies, headers, SQL messages, email addresses,
 * tokens, secrets, storage paths, or user-supplied error messages into logs.
 */
export function buildStructuredLogEntry(input: {
  timestamp: string
  level: StructuredLogLevel
  event: string
  requestId: string
  environment: string
  attributes?: Record<string, unknown>
}): StructuredLogEntry {
  const entry: StructuredLogEntry = {
    timestamp: input.timestamp,
    level: input.level,
    event: safeIdentifier(input.event) || 'unclassified',
    request_id: input.requestId,
    environment: input.environment === 'production' || input.environment === 'staging'
      ? input.environment
      : 'development',
  }

  const attributes = input.attributes || {}
  const moduleName = safeIdentifier(attributes.module)
  const operation = safeIdentifier(attributes.operation)
  const resourceType = safeIdentifier(attributes.resource_type)
  const errorCode = attributes.error_code

  if (moduleName) entry.module = moduleName
  if (operation) entry.operation = operation
  if (resourceType) entry.resource_type = resourceType
  if (typeof errorCode === 'string' && SAFE_ERROR_CODE.test(errorCode)) entry.error_code = errorCode
  if (typeof attributes.actor_type === 'string' && ALLOWED_ACTOR_TYPES.has(attributes.actor_type)) {
    entry.actor_type = attributes.actor_type as StructuredLogAttributes['actor_type']
  }
  if (Number.isInteger(attributes.status_code) && Number(attributes.status_code) >= 100 && Number(attributes.status_code) <= 599) {
    entry.status_code = Number(attributes.status_code)
  }
  if (Number.isInteger(attributes.duration_ms) && Number(attributes.duration_ms) >= 0 && Number(attributes.duration_ms) <= 86_400_000) {
    entry.duration_ms = Number(attributes.duration_ms)
  }
  if (typeof attributes.success === 'boolean') entry.success = attributes.success

  return entry
}

export function logStructuredEvent(
  event: H3Event,
  level: StructuredLogLevel,
  eventName: string,
  attributes: Record<string, unknown> = {},
): void {
  const config = useRuntimeConfig(event)
  const environment = String(config.public.appEnv || 'development').toLowerCase()
  const entry = buildStructuredLogEntry({
    timestamp: new Date().toISOString(),
    level,
    event: eventName,
    requestId: getRequestId(event),
    environment,
    attributes,
  })
  const line = JSON.stringify(entry)

  if (level === 'error') console.error(line)
  else if (level === 'warn') console.warn(line)
  else console.info(line)
}
