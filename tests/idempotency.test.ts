import { afterEach, describe, expect, it, vi } from 'vitest'
import type { IdempotencyClaim } from '../server/utils/idempotency'
import {
  canonicalizeJson,
  claimIdempotency,
  completeIdempotency,
  hashIdempotencyPayload,
  IdempotencyStoreError,
  releaseIdempotency,
  validateIdempotencyKey,
  validateOperationKey,
} from '../server/utils/idempotency'

const { rpcMock, serviceClientMock } = vi.hoisted(() => {
  const rpc = vi.fn()
  return { rpcMock: rpc, serviceClientMock: vi.fn(() => ({ rpc })) }
})

vi.mock('../server/utils/supabase', () => ({
  createSupabaseServiceClient: serviceClientMock,
}))

afterEach(() => {
  rpcMock.mockReset()
  serviceClientMock.mockClear()
})

const EVENT = {} as never
const IDENTITY = { id: '11111111-1111-4111-8111-111111111111' }
const CLAIM: IdempotencyClaim = {
  status: 'CLAIMED',
  recordId: '22222222-2222-4222-8222-222222222222',
  claimToken: '33333333-3333-4333-8333-333333333333',
  leaseExpiresAt: '2026-12-09T03:00:00.000Z',
  expiresAt: '2026-12-10T02:55:00.000Z',
}

describe('idempotency key and operation validation', () => {
  it('accepts UUID and safe opaque client keys within the API contract limit', () => {
    expect(validateIdempotencyKey('9b1d4c2e-7a3f-4d6b-9c1e-5a2f8b3d7c40')).toBe('9b1d4c2e-7a3f-4d6b-9c1e-5a2f8b3d7c40')
    expect(validateIdempotencyKey('client.key_0001')).toBe('client.key_0001')
    expect(validateIdempotencyKey('a'.repeat(64))).toBe('a'.repeat(64))
  })

  it('rejects missing, too-short, too-long and unsafe key values', () => {
    for (const value of [undefined, '', 'short', 'a'.repeat(65), 'contains spaces', 'bad\nkey']) {
      expect(() => validateIdempotencyKey(value)).toThrow(/Idempotency-Key/)
    }
  })

  it('accepts stable versioned operation identifiers and rejects arbitrary values', () => {
    expect(validateOperationKey('users.create.v1')).toBe('users.create.v1')
    expect(() => validateOperationKey('Users Create')).toThrow(/Operation key/)
    expect(() => validateOperationKey('users/' + 'x'.repeat(130))).toThrow(/Operation key/)
  })
})

describe('canonical request fingerprinting', () => {
  it('sorts nested object keys while preserving array order', () => {
    expect(canonicalizeJson({ z: 1, a: { y: true, b: 2 }, items: [3, 1] }))
      .toBe('{"a":{"b":2,"y":true},"items":[3,1],"z":1}')
  })

  it('preserves __proto__ as an ordinary JSON key when canonicalizing', () => {
    const payload = JSON.parse('{"__proto__":{"role":"admin"},"name":"asset"}')
    expect(canonicalizeJson(payload)).toBe('{"__proto__":{"role":"admin"},"name":"asset"}')
  })

  it('produces the same SHA-256 for semantically equal JSON objects', async () => {
    const first = await hashIdempotencyPayload({ name: 'asset', detail: { region: 'west', code: 'A1' } })
    const second = await hashIdempotencyPayload({ detail: { code: 'A1', region: 'west' }, name: 'asset' })
    expect(first).toBe(second)
    expect(first).toMatch(/^[a-f0-9]{64}$/)
  })

  it('does not collapse different array order or values', async () => {
    const first = await hashIdempotencyPayload({ items: ['A', 'B'] })
    const second = await hashIdempotencyPayload({ items: ['B', 'A'] })
    expect(first).not.toBe(second)
  })

  it('rejects non-JSON values rather than silently fingerprinting them', () => {
    expect(() => canonicalizeJson({ value: undefined })).toThrow(/undefined/)
    expect(() => canonicalizeJson({ value: Number.NaN })).toThrow(/non-finite/)
    expect(() => canonicalizeJson(new Date())).toThrow(/plain JSON/)
  })
})

describe('durable idempotency RPC integration', () => {
  it('claims a request using the trusted app identity and canonical request hash', async () => {
    rpcMock.mockResolvedValue({ data: {
      status: 'CLAIMED',
      record_id: CLAIM.recordId,
      claim_token: CLAIM.claimToken,
      lease_expires_at: CLAIM.leaseExpiresAt,
      expires_at: CLAIM.expiresAt,
    }, error: null })
    const result = await claimIdempotency(EVENT, IDENTITY, 'users.create.v1', 'request-key-0001', { name: 'asset' })
    expect(result).toEqual(CLAIM)
    expect(serviceClientMock).toHaveBeenCalledWith(EVENT)
    expect(rpcMock).toHaveBeenCalledWith('claim_api_idempotency_key', expect.objectContaining({
      p_actor_user_id: IDENTITY.id,
      p_operation_key: 'users.create.v1',
      p_idempotency_key: 'request-key-0001',
      p_request_hash: expect.stringMatching(/^[a-f0-9]{64}$/),
    }))
  })

  it('returns a typed replay decision with the saved response', async () => {
    rpcMock.mockResolvedValue({
      data: { status: 'REPLAY', record_id: CLAIM.recordId, response_status: 201, response_body: { id: 'asset-1' }, completed_at: CLAIM.leaseExpiresAt },
      error: null,
    })
    const result = await claimIdempotency(EVENT, IDENTITY, 'users.create.v1', 'request-key-0001', { name: 'asset' })
    expect(result).toEqual({
      status: 'REPLAY',
      recordId: CLAIM.recordId,
      responseStatus: 201,
      responseBody: { id: 'asset-1' },
      completedAt: CLAIM.leaseExpiresAt,
    })
  })

  it('returns conflict and active-operation decisions without running a mutation', async () => {
    rpcMock.mockResolvedValueOnce({ data: { status: 'CONFLICT', record_id: CLAIM.recordId }, error: null })
    rpcMock.mockResolvedValueOnce({ data: { status: 'IN_PROGRESS', record_id: CLAIM.recordId, retry_after_seconds: 17 }, error: null })
    const conflict = await claimIdempotency(EVENT, IDENTITY, 'users.create.v1', 'request-key-0001', { name: 'other' })
    const active = await claimIdempotency(EVENT, IDENTITY, 'users.create.v1', 'request-key-0001', { name: 'asset' })
    expect(conflict.status).toBe('CONFLICT')
    expect(active).toMatchObject({ status: 'IN_PROGRESS', retryAfterSeconds: 17 })
  })

  it('returns reconciliation state rather than silently re-running uncertain work', async () => {
    rpcMock.mockResolvedValue({
      data: { status: 'RECONCILIATION_REQUIRED', record_id: CLAIM.recordId, failure_code: 'EXTERNAL_SIDE_EFFECT_UNKNOWN' },
      error: null,
    })
    const result = await claimIdempotency(EVENT, IDENTITY, 'users.create.v1', 'request-key-0001', { name: 'asset' })
    expect(result).toMatchObject({ status: 'RECONCILIATION_REQUIRED', failureCode: 'EXTERNAL_SIDE_EFFECT_UNKNOWN' })
  })

  it('completes with a safe bounded response DTO', async () => {
    rpcMock.mockResolvedValue({ data: { status: 'COMPLETED' }, error: null })
    await expect(completeIdempotency(EVENT, CLAIM, 201, { id: 'asset-1' })).resolves.toBeUndefined()
    expect(rpcMock).toHaveBeenCalledWith('complete_api_idempotency_key', {
      p_record_id: CLAIM.recordId,
      p_claim_token: CLAIM.claimToken,
      p_response_status: 201,
      p_response_body: { id: 'asset-1' },
    })
  })

  it('rejects oversized response bodies before calling the database', async () => {
    await expect(completeIdempotency(EVENT, CLAIM, 201, { data: 'x'.repeat(70_000) })).rejects.toThrow(/64 KiB/)
    expect(rpcMock).not.toHaveBeenCalled()
  })

  it('releases to retryable only when caller explicitly confirms no side effect', async () => {
    rpcMock.mockResolvedValueOnce({ data: { status: 'RETRYABLE' }, error: null })
    rpcMock.mockResolvedValueOnce({ data: { status: 'RECONCILIATION_REQUIRED' }, error: null })
    await expect(releaseIdempotency(EVENT, CLAIM, true, 'PRE_SIDE_EFFECT_FAILURE')).resolves.toBe('RETRYABLE')
    await expect(releaseIdempotency(EVENT, CLAIM, false, 'EXTERNAL_SIDE_EFFECT_UNKNOWN')).resolves.toBe('RECONCILIATION_REQUIRED')
  })

  it('fails closed when the durable RPC store is unavailable', async () => {
    rpcMock.mockResolvedValue({ data: null, error: { message: 'sensitive SQL error and request values' } })
    await expect(claimIdempotency(EVENT, IDENTITY, 'users.create.v1', 'request-key-0001', {}))
      .rejects.toBeInstanceOf(IdempotencyStoreError)
  })
})
