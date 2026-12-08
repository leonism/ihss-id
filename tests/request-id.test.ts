import { afterEach, describe, expect, it, vi } from 'vitest'
import { getRequestId, isValidRequestId } from '../server/utils/auth-contract'

afterEach(() => vi.unstubAllGlobals())

describe('request id format', () => {
  it('accepts supported UUID versions (v1-v8) including v4 and v7', () => {
    expect(isValidRequestId('11111111-1111-4111-8111-111111111111')).toBe(true) // v4
    expect(isValidRequestId('018f3f7c-6a2b-7c8d-8e9f-0a1b2c3d4e5f')).toBe(true) // v7
    expect(isValidRequestId('11111111-1111-1111-8111-111111111111')).toBe(true) // v1
    expect(isValidRequestId(crypto.randomUUID())).toBe(true)
  })

  it('rejects invalid/unsupported values', () => {
    expect(isValidRequestId('00000000-0000-0000-0000-000000000001')).toBe(false) // version 0
    expect(isValidRequestId(`req_${crypto.randomUUID()}`)).toBe(false)
    expect(isValidRequestId('not-a-uuid')).toBe(false)
    expect(isValidRequestId(null)).toBe(false)
  })

  it('getRequestId preserves generated UUID v4 and accepts valid incoming header', () => {
    vi.stubGlobal('getHeader', (event: any, name: string) => event.node.req.headers[name.toLowerCase()])
    const generated = getRequestId({ context: {}, node: { req: { headers: {} } } } as any)
    expect(generated).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i)

    const incoming = getRequestId({ context: {}, node: { req: { headers: { 'x-request-id': '018f3f7c-6a2b-7c8d-8e9f-0a1b2c3d4e5f' } } } } as any)
    expect(incoming).toBe('018f3f7c-6a2b-7c8d-8e9f-0a1b2c3d4e5f')
  })
})
