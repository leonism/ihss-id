import { afterEach, describe, expect, it, vi } from 'vitest'
import { buildStructuredLogEntry, logStructuredEvent } from '../server/utils/structured-log'

describe('buildStructuredLogEntry', () => {
  it('keeps allowed operational fields and normalizes safe identifiers', () => {
    const entry = buildStructuredLogEntry({
      timestamp: '2026-12-09T00:00:00.000Z',
      level: 'error',
      event: 'AUTH.AUDIT_WRITE_FAILED',
      requestId: '11111111-1111-4111-8111-111111111111',
      environment: 'production',
      attributes: {
        module: 'Auth',
        operation: 'Audit_Write',
        error_code: 'DEPENDENCY_UNAVAILABLE',
        actor_type: 'SYSTEM',
        status_code: 503,
        duration_ms: 120,
        success: false,
      },
    })

    expect(entry).toMatchObject({
      level: 'error',
      event: 'auth.audit_write_failed',
      request_id: '11111111-1111-4111-8111-111111111111',
      environment: 'production',
      module: 'auth',
      operation: 'audit_write',
      error_code: 'DEPENDENCY_UNAVAILABLE',
      actor_type: 'SYSTEM',
      status_code: 503,
      duration_ms: 120,
      success: false,
    })
  })

  it('drops arbitrary or sensitive fields rather than logging them', () => {
    const entry = buildStructuredLogEntry({
      timestamp: '2026-12-09T00:00:00.000Z',
      level: 'error',
      event: 'auth.failure',
      requestId: '11111111-1111-4111-8111-111111111111',
      environment: 'production',
      attributes: {
        email: 'alice@example.test',
        access_token: 'token-secret',
        password: 'do-not-log',
        authorization: 'Bearer abc',
        sql: 'select secret',
        message: 'database error with user data',
        module: 'auth',
      },
    })

    const serialized = JSON.stringify(entry)
    expect(serialized).toContain('"module":"auth"')
    expect(serialized).not.toContain('alice@example.test')
    expect(serialized).not.toContain('token-secret')
    expect(serialized).not.toContain('do-not-log')
    expect(serialized).not.toContain('Bearer')
    expect(serialized).not.toContain('select secret')
    expect(serialized).not.toContain('database error')
  })

  it('rejects malformed error codes, status codes and unbounded durations', () => {
    const entry = buildStructuredLogEntry({
      timestamp: '2026-12-09T00:00:00.000Z',
      level: 'warn',
      event: 'ops.warning',
      requestId: '11111111-1111-4111-8111-111111111111',
      environment: 'unknown-env',
      attributes: {
        error_code: 'error message with spaces',
        status_code: 999,
        duration_ms: -1,
        actor_type: 'ROOT',
      },
    })

    expect(entry.environment).toBe('development')
    expect(entry).not.toHaveProperty('error_code')
    expect(entry).not.toHaveProperty('status_code')
    expect(entry).not.toHaveProperty('duration_ms')
    expect(entry).not.toHaveProperty('actor_type')
  })
})

describe('logStructuredEvent', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('logs a request-correlated JSON record without copying caller secrets', () => {
    const error = vi.fn()
    vi.stubGlobal('getHeader', (_event: any, name: string) => name === 'x-request-id'
      ? '11111111-1111-4111-8111-111111111111'
      : undefined)
    vi.stubGlobal('useRuntimeConfig', () => ({ public: { appEnv: 'production' } }))
    vi.stubGlobal('console', { ...console, error, warn: vi.fn(), info: vi.fn() })

    logStructuredEvent(
      { context: {}, node: { req: { headers: {} } } } as any,
      'error',
      'auth.audit_write_failed',
      { module: 'auth', error_code: 'DEPENDENCY_UNAVAILABLE', email: 'alice@example.test' },
    )

    expect(error).toHaveBeenCalledOnce()
    const output = String(error.mock.calls[0][0])
    expect(output).toContain('11111111-1111-4111-8111-111111111111')
    expect(output).toContain('DEPENDENCY_UNAVAILABLE')
    expect(output).not.toContain('alice@example.test')
  })
})
