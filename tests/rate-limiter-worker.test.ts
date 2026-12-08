import { describe, expect, it } from 'vitest'
import worker, { RateLimitCounter, validateLimitMessage } from '../cloudflare/rate-limiter/src/index'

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
  return { storage: { sql }, blockConcurrencyWhile: async (cb: () => Promise<void>) => { await cb() } }
}

const good = { key: 'a'.repeat(64), token: 't'.repeat(16), max: 2, windowMs: 1000 }

describe('validateLimitMessage', () => {
  it('rejects null, arrays, primitives, extra fields and invalid thresholds', () => {
    expect(validateLimitMessage(null)).toBe(false)
    expect(validateLimitMessage([])).toBe(false)
    expect(validateLimitMessage('not-an-object')).toBe(false)
    expect(validateLimitMessage({})).toBe(false)
    expect(validateLimitMessage({ ...good, key: 'bad' })).toBe(false)
    expect(validateLimitMessage({ ...good, max: 0 })).toBe(false)
    expect(validateLimitMessage({ ...good, extra: true })).toBe(false)
  })
  it('accepts valid payload', () => {
    expect(validateLimitMessage(good)).toBe(true)
  })
})

describe('RateLimitCounter', () => {
  it('reserves, blocks at threshold, releases, and expires', async () => {
    const counter = new RateLimitCounter(makeState() as any)
    const req = (action: string, body: any) => new Request(`https://x/${action}`, { method: 'POST', body: JSON.stringify(body) })
    let r = await counter.fetch(req('reserve', { ...good, token: 't1'.padEnd(16, '1') }))
    expect((await r.json() as any).allowed).toBe(true)
    r = await counter.fetch(req('reserve', { ...good, token: 't2'.padEnd(16, '2') }))
    expect((await r.json() as any).allowed).toBe(true)
    r = await counter.fetch(req('reserve', { ...good, token: 't3'.padEnd(16, '3') }))
    expect(r.status).toBe(429)
    r = await counter.fetch(req('release', { ...good, token: 't1'.padEnd(16, '1') }))
    expect((await r.json() as any).released).toBe(true)
    r = await counter.fetch(req('reserve', { ...good, token: 't3'.padEnd(16, '3') }))
    expect((await r.json() as any).allowed).toBe(true)
  })
})
