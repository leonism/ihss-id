import { describe, expect, it, vi, afterEach } from 'vitest'
import worker, { RateLimitCounter, validateLimitMessage } from '../cloudflare/rate-limiter/src/index'

/**
 * These tests use a deterministic in-memory SQL mock and injected clock.
 * They prove reservation/expiry/cleanup logic and request validation.
 * They do NOT prove real Durable Object SQLite behavior, isolate concurrency,
 * or Cloudflare runtime/network semantics. Wrangler dry-run (CI) validates config.
 */

function makeState() {
  const rows: Array<{ token: string; expires_at: number }> = []
  const sql = {
    exec<T = any>(_query: string, ...values: any[]) {
      const q = _query.toLowerCase()
      if (q.startsWith('create table') || q.startsWith('create index')) return { toArray: () => [] as T[] }
      if (q.startsWith('delete from attempts where expires_at <=')) {
        const now = values[0] as number
        for (let i = rows.length - 1; i >= 0; i--) if (rows[i].expires_at <= now) rows.splice(i, 1)
        return { toArray: () => [] as T[] }
      }
      if (q.startsWith('delete from attempts where token = ?')) {
        const token = values[0] as string
        for (let i = rows.length - 1; i >= 0; i--) if (rows[i].token === token) rows.splice(i, 1)
        return { toArray: () => [] as T[] }
      }
      if (q.startsWith('select count(*)')) return { toArray: () => [{ count: rows.length }] as T[] }
      if (q.startsWith('select min(expires_at)')) {
        const min = rows.length ? Math.min(...rows.map(r => r.expires_at)) : null
        return { toArray: () => [{ expires_at: min }] as T[] }
      }
      if (q.startsWith('insert or ignore')) {
        const [token, expires_at] = values as [string, number]
        if (!rows.some(r => r.token === token)) rows.push({ token, expires_at })
        return { toArray: () => [] as T[] }
      }
      throw new Error(`unexpected sql: ${_query}`)
    },
  }
  return {
    rows,
    state: { storage: { sql }, blockConcurrencyWhile: async (cb: () => Promise<void>) => { await cb() } },
  }
}

const good = { key: 'a'.repeat(64), token: 't'.repeat(16), max: 2, windowMs: 1000 }
const req = (action: string, body: any, method = 'POST') =>
  new Request(`https://x/${action}`, { method, body: method === 'POST' ? JSON.stringify(body) : undefined })

afterEach(() => { vi.unstubAllGlobals() })

describe('validateLimitMessage', () => {
  it('rejects invalid payload types and shapes', () => {
    for (const bad of [null, [], 'x', 1, true, false, undefined]) {
      expect(validateLimitMessage(bad as any)).toBe(false)
    }
    expect(validateLimitMessage({})).toBe(false)
    expect(validateLimitMessage({ ...good, extra: 1 })).toBe(false)
    const missing = { ...good } as any; delete missing.key
    expect(validateLimitMessage(missing)).toBe(false)
  })

  it('rejects invalid field values', () => {
    expect(validateLimitMessage({ ...good, key: 'bad' })).toBe(false)
    expect(validateLimitMessage({ ...good, key: 'A'.repeat(64) })).toBe(false)
    expect(validateLimitMessage({ ...good, token: 'short' })).toBe(false)
    expect(validateLimitMessage({ ...good, token: 'x'.repeat(129) })).toBe(false)
    expect(validateLimitMessage({ ...good, max: 0 })).toBe(false)
    expect(validateLimitMessage({ ...good, max: 1001 })).toBe(false)
    expect(validateLimitMessage({ ...good, max: 1.2 })).toBe(false)
    expect(validateLimitMessage({ ...good, windowMs: 999 })).toBe(false)
    expect(validateLimitMessage({ ...good, windowMs: 3600001 })).toBe(false)
    expect(validateLimitMessage({ ...good, windowMs: 1000.5 })).toBe(false)
  })

  it('accepts valid payload', () => {
    expect(validateLimitMessage(good)).toBe(true)
  })
})

describe('RateLimitCounter', () => {
  it('accepts the Cloudflare Durable Object constructor signature', async () => {
    const counter = new RateLimitCounter(makeState().state as any, {} as any)
    const response = await counter.fetch(req('reserve', good))
    expect(response.status).toBe(200)
  })

  it('initializes schema on construction', async () => {
    const calls: string[] = []
    const state = { storage: { sql: { exec: (q: string) => { calls.push(q.toLowerCase()); return { toArray: () => [] } } } }, blockConcurrencyWhile: async (cb: any) => cb() }
    new RateLimitCounter(state as any, undefined, () => 0)
    expect(calls.some(c => c.includes('create table if not exists attempts'))).toBe(true)
    expect(calls.some(c => c.includes('create index if not exists attempts_expires_at_idx'))).toBe(true)
  })

  it('accepts reservations under threshold', async () => {
    const counter = new RateLimitCounter(makeState().state as any, undefined, () => 1000)
    const r = await counter.fetch(req('reserve', { ...good, token: 't1'.padEnd(16, '1') }))
    expect(r.status).toBe(200)
    expect(await r.json()).toEqual({ allowed: true, retryAfterSeconds: 0 })
  })

  it('enforces threshold with 429 and retry-after', async () => {
    let now = 1000
    const counter = new RateLimitCounter(makeState().state as any, undefined, () => now)
    await counter.fetch(req('reserve', { ...good, token: 't1'.padEnd(16, '1') }))
    await counter.fetch(req('reserve', { ...good, token: 't2'.padEnd(16, '2') }))
    const r = await counter.fetch(req('reserve', { ...good, token: 't3'.padEnd(16, '3') }))
    expect(r.status).toBe(429)
    expect(await r.json()).toEqual({ allowed: false, retryAfterSeconds: 1 })
  })

  it('expires reservations after window using deterministic clock and cleans rows', async () => {
    let now = 1000
    const { state, rows } = makeState()
    const counter = new RateLimitCounter(state as any, undefined, () => now)
    await counter.fetch(req('reserve', { ...good, token: 't1'.padEnd(16, '1'), windowMs: 1000 }))
    await counter.fetch(req('reserve', { ...good, token: 't2'.padEnd(16, '2'), windowMs: 1000 }))
    now = 2001 // past expiry
    const r = await counter.fetch(req('reserve', { ...good, token: 't3'.padEnd(16, '3'), windowMs: 1000 }))
    expect(r.status).toBe(200)
    expect((await r.json() as any).allowed).toBe(true)
    // expired rows cleaned; only t3 remains
    expect(rows.map(r => r.token)).toEqual(['t3'.padEnd(16, '3')])
  })

  it('releases a reservation', async () => {
    const { state, rows } = makeState()
    const counter = new RateLimitCounter(state as any, undefined, () => 1000)
    await counter.fetch(req('reserve', { ...good, token: 't1'.padEnd(16, '1') }))
    const r = await counter.fetch(req('release', { ...good, token: 't1'.padEnd(16, '1') }))
    expect(await r.json()).toEqual({ released: true })
    expect(rows).toHaveLength(0)
  })

  it('duplicate reservation token is ignored (no double count)', async () => {
    const { state, rows } = makeState()
    const counter = new RateLimitCounter(state as any, undefined, () => 1000)
    await counter.fetch(req('reserve', { ...good, token: 't1'.padEnd(16, '1') }))
    await counter.fetch(req('reserve', { ...good, token: 't1'.padEnd(16, '1') }))
    expect(rows).toHaveLength(1)
  })

  it('handles concurrent reservations deterministically in-process', async () => {
    const counter = new RateLimitCounter(makeState().state as any, undefined, () => 1000)
    const results = await Promise.all([
      counter.fetch(req('reserve', { ...good, max: 1, token: 't1'.padEnd(16, '1') })),
      counter.fetch(req('reserve', { ...good, max: 1, token: 't2'.padEnd(16, '2') })),
    ])
    const statuses = results.map(r => r.status).sort()
    expect(statuses).toEqual([200, 429])
  })

  it('rejects invalid JSON, invalid payload, wrong method, unknown action', async () => {
    const counter = new RateLimitCounter(makeState().state as any, undefined, () => 1000)
    const badJson = await counter.fetch(new Request('https://x/reserve', { method: 'POST', body: '{' }))
    expect(badJson.status).toBe(400)
    for (const body of [null, [], 'x', 1, true]) {
      const r = await counter.fetch(new Request('https://x/reserve', { method: 'POST', body: JSON.stringify(body) }))
      expect(r.status).toBe(400)
    }
    const badPayload = await counter.fetch(req('reserve', { ...good, key: 'nope' }))
    expect(badPayload.status).toBe(400)
    const badMethod = await counter.fetch(new Request('https://x/reserve', { method: 'GET' }))
    expect(badMethod.status).toBe(405)
    const unknown = await counter.fetch(req('nope', good))
    expect(unknown.status).toBe(404)
  })
})

describe('worker fetch (service entry)', () => {
  it('rejects invalid method/action/json/payload and missing binding behavior', async () => {
    const env = { LIMITERS: { getByName: (_k: string) => ({ fetch: (r: Request) => new RateLimitCounter(makeState().state as any, undefined, () => 1000).fetch(r) }) } }
    expect((await worker.fetch(new Request('https://x/reserve', { method: 'GET' }), env as any)).status).toBe(405)
    expect((await worker.fetch(new Request('https://x/nope', { method: 'POST', body: JSON.stringify(good) }), env as any)).status).toBe(404)
    expect((await worker.fetch(new Request('https://x/reserve', { method: 'POST', body: '{' }), env as any)).status).toBe(400)
    for (const body of [null, [], 'x', 1, true, {}]) {
      expect((await worker.fetch(new Request('https://x/reserve', { method: 'POST', body: JSON.stringify(body) }), env as any)).status).toBe(400)
    }
  })

  it('fails when DO binding missing (app must treat as unavailable)', async () => {
    // Worker assumes binding exists; missing binding throws. App-side fail-closed is tested below.
    await expect(worker.fetch(req('reserve', good), {} as any)).rejects.toBeTruthy()
  })
})

describe('app fail-closed rate-limit behavior', () => {
  it('throws DEPENDENCY_UNAVAILABLE when service binding missing in production', async () => {
    vi.stubGlobal('useRuntimeConfig', () => ({ public: { appEnv: 'production' } }))
    vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
    vi.stubGlobal('getHeader', (event: any, name: string) => event.node.req.headers[name.toLowerCase()])
    const { reserveAuthenticationAttempts } = await import('../server/utils/rate-limit')
    const event = { node: { req: { headers: { 'cf-connecting-ip': '203.0.113.10' } } }, context: { cloudflare: { env: {} } } } as any
    await expect(reserveAuthenticationAttempts(event, 'a@b.com')).rejects.toMatchObject({ statusCode: 503, data: { code: 'DEPENDENCY_UNAVAILABLE' } })
  })
})


describe('app inline Durable Object rate-limit behavior', () => {
  it('uses the inline Durable Object namespace for staging reservations and releases', async () => {
    const calls: Array<{ name: string; action: string; key: string }> = []
    const secret = 'synthetic-test-only-secret-material-000000000000'
    vi.stubGlobal('getHeader', (_event: any, name: string) =>
      name.toLowerCase() === 'cf-connecting-ip' ? '203.0.113.10' : undefined,
    )
    vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
    const event = {
      node: { req: { headers: { 'cf-connecting-ip': '203.0.113.10' } } },
      context: {
        cloudflare: {
          env: {
            IHSS_RATE_LIMIT_HMAC_SECRET: secret,
            IHSS_RATE_LIMIT_COUNTER: {
              getByName(name: string) {
                return {
                  async fetch(request: Request) {
                    const body = await request.json() as { key: string }
                    calls.push({ name, action: new URL(request.url).pathname, key: body.key })
                    return Response.json(
                      new URL(request.url).pathname === '/release'
                        ? { released: true }
                        : { allowed: true, retryAfterSeconds: 0 },
                    )
                  },
                }
              },
            },
          },
        },
      },
    } as any

    const { reserveAuthenticationAttempts } = await import('../server/utils/rate-limit')
    const lease = await reserveAuthenticationAttempts(event, 'Alice@example.com')
    expect(lease.allowed).toBe(true)
    await lease.release()

    expect(calls.map(call => call.action)).toEqual(['/reserve', '/reserve', '/release', '/release'])
    expect(calls.every(call => /^[a-f0-9]{64}$/.test(call.name))).toBe(true)
    expect(calls.every(call => call.name === call.key)).toBe(true)
    expect(calls.some(call => call.key.includes('Alice'))).toBe(false)
  })
})
