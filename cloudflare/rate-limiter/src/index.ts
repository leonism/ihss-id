type SqlCursor<T> = { toArray(): T[] }
type SqlStorage = { exec<T = unknown>(query: string, ...values: unknown[]): SqlCursor<T> }
type DurableObjectStateLike = {
  storage: { sql: SqlStorage }
  blockConcurrencyWhile(callback: () => Promise<void>): void
}
type DurableObjectStubLike = { fetch(request: Request): Promise<Response> }
type DurableObjectNamespaceLike = { getByName(name: string): DurableObjectStubLike }
type Env = { LIMITERS: DurableObjectNamespaceLike }

type LimitMessage = {
  key?: string
  token?: string
  max?: number
  windowMs?: number
}

export function validateLimitMessage(input: unknown): input is Required<LimitMessage> {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return false
  const value = input as Record<string, unknown>
  const allowedKeys = new Set(['key', 'token', 'max', 'windowMs'])
  if (Object.keys(value).length !== 4 || Object.keys(value).some(key => !allowedKeys.has(key))) return false

  return typeof value.key === 'string'
    && /^[a-f0-9]{64}$/.test(value.key)
    && typeof value.token === 'string'
    && value.token.length >= 16
    && value.token.length <= 128
    && Number.isInteger(value.max)
    && Number(value.max) >= 1
    && Number(value.max) <= 1000
    && Number.isInteger(value.windowMs)
    && Number(value.windowMs) >= 1000
    && Number(value.windowMs) <= 60 * 60 * 1000
}

export class RateLimitCounter {
  private readonly state: DurableObjectStateLike
  private readonly now: () => number

  constructor(
    state: DurableObjectStateLike,
    envOrNow?: unknown | (() => number),
    now: () => number = () => Date.now(),
  ) {
    this.state = state
    // Cloudflare constructs Durable Objects with (state, env). Keep the
    // optional second-argument clock only for the existing deterministic tests.
    this.now = typeof envOrNow === 'function' ? envOrNow as () => number : now
    state.blockConcurrencyWhile(async () => {
      state.storage.sql.exec(
        'CREATE TABLE IF NOT EXISTS attempts (token TEXT PRIMARY KEY, expires_at INTEGER NOT NULL)',
      )
      state.storage.sql.exec('CREATE INDEX IF NOT EXISTS attempts_expires_at_idx ON attempts (expires_at)')
    })
  }

  async fetch(request: Request): Promise<Response> {
    if (request.method !== 'POST') return new Response('Method not allowed', { status: 405 })

    const action = new URL(request.url).pathname.replace(/^\//, '')
    let body: LimitMessage
    try {
      body = await request.json() as LimitMessage
    } catch {
      return Response.json({ error: 'invalid_json' }, { status: 400 })
    }

    if (!validateLimitMessage(body)) {
      return Response.json({ error: 'invalid_request' }, { status: 400 })
    }

    if (action === 'release') {
      this.state.storage.sql.exec('DELETE FROM attempts WHERE token = ?', body.token)
      return Response.json({ released: true })
    }

    if (action !== 'reserve') {
      return Response.json({ error: 'not_found' }, { status: 404 })
    }

    const now = this.now()
    this.state.storage.sql.exec('DELETE FROM attempts WHERE expires_at <= ?', now)

    // All SQL operations here are synchronous and execute in one Durable
    // Object turn, so simultaneous reservations for this key are serialized.
    const current = this.state.storage.sql
      .exec<{ count: number }>('SELECT COUNT(*) AS count FROM attempts')
      .toArray()[0]?.count ?? 0

    if (current >= body.max) {
      const earliest = this.state.storage.sql
        .exec<{ expires_at: number | null }>('SELECT MIN(expires_at) AS expires_at FROM attempts')
        .toArray()[0]?.expires_at
      const retryAfterSeconds = Math.max(1, Math.ceil(((earliest || now + 1000) - now) / 1000))
      return Response.json({ allowed: false, retryAfterSeconds }, { status: 429 })
    }

    this.state.storage.sql.exec(
      'INSERT OR IGNORE INTO attempts (token, expires_at) VALUES (?, ?)',
      body.token,
      now + body.windowMs,
    )
    return Response.json({ allowed: true, retryAfterSeconds: 0 })
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method !== 'POST') return new Response('Method not allowed', { status: 405 })

    const action = new URL(request.url).pathname.replace(/^\//, '')
    if (action !== 'reserve' && action !== 'release') {
      return Response.json({ error: 'not_found' }, { status: 404 })
    }

    let body: LimitMessage
    try {
      body = await request.json() as LimitMessage
    } catch {
      return Response.json({ error: 'invalid_json' }, { status: 400 })
    }
    if (!validateLimitMessage(body)) {
      return Response.json({ error: 'invalid_request' }, { status: 400 })
    }

    const stub = env.LIMITERS.getByName(body.key)
    return stub.fetch(new Request(`https://rate-limit.internal/${action}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(body),
    }))
  },
}
