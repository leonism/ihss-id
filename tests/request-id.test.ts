import { describe, expect, it } from 'vitest'

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

describe('request id format', () => {
  it('uuid regex accepts canonical uuid', () => {
    expect(UUID_RE.test('11111111-1111-4111-8111-111111111111')).toBe(true)
  })
  it('uuid regex rejects old req_ prefix format', () => {
    expect(UUID_RE.test(`req_${crypto.randomUUID()}`)).toBe(false)
  })
})
