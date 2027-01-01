import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  getCloudflareContext: vi.fn(),
  getRateLimitHmacSecret: vi.fn(),
  setHeader: vi.fn(),
  setResponseStatus: vi.fn(),
  useRuntimeConfig: vi.fn(),
}))

vi.mock('../server/utils/cloudflare-env', () => ({
  getCloudflareContext: mocks.getCloudflareContext,
  getRateLimitHmacSecret: mocks.getRateLimitHmacSecret,
}))

function installGlobals() {
  vi.stubGlobal('defineEventHandler', (handler: any) => handler)
  vi.stubGlobal('setHeader', mocks.setHeader)
  vi.stubGlobal('setResponseStatus', mocks.setResponseStatus)
  vi.stubGlobal('useRuntimeConfig', mocks.useRuntimeConfig)
}

const secret = 'synthetic-test-only-secret-material-000000000000'

describe('GET /api/ready', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    installGlobals()
    mocks.useRuntimeConfig.mockReturnValue({
      supabaseServiceRoleKey: '',
      public: {
        appEnv: 'production',
        appUrl: 'https://ihss.example.org',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: '',
        supabasePublishableKey: 'sb_publishable_synthetic',
      },
    })
    mocks.getCloudflareContext.mockReturnValue({
      env: {
        SUPABASE_SECRET_KEY: 'synthetic-server-key',
        IHSS_RATE_LIMIT_HMAC_SECRET: secret,
        IHSS_RATE_LIMITER: { fetch: vi.fn() },
      },
    })
    mocks.getRateLimitHmacSecret.mockReturnValue(secret)
  })

  afterEach(() => vi.unstubAllGlobals())

  it('returns only a generic ready result when production config is present', async () => {
    const handler = (await import('../server/api/ready.get')).default as any
    const event = { context: {} }
    const result = await handler(event)

    expect(mocks.setResponseStatus).toHaveBeenCalledWith(event, 200)
    expect(mocks.setHeader).toHaveBeenCalledWith(event, 'Cache-Control', 'no-store')
    expect(result).toMatchObject({ status: 'ready', service: 'ihss' })
    expect(JSON.stringify(result)).not.toContain(secret)
    expect(JSON.stringify(result)).not.toContain('synthetic-server-key')
  })

  it('accepts the staging Durable Object binding without a service Worker', async () => {
    mocks.getCloudflareContext.mockReturnValue({
      env: {
        SUPABASE_SECRET_KEY: 'synthetic-server-key',
        IHSS_RATE_LIMIT_HMAC_SECRET: secret,
        IHSS_RATE_LIMIT_COUNTER: { getByName: vi.fn() },
      },
    })

    const handler = (await import('../server/api/ready.get')).default as any
    const event = { context: {} }
    const result = await handler(event)

    expect(mocks.setResponseStatus).toHaveBeenCalledWith(event, 200)
    expect(result).toMatchObject({ status: 'ready', service: 'ihss' })
  })

  it('returns a generic 503 without disclosing missing configuration', async () => {
    mocks.useRuntimeConfig.mockReturnValue({
      supabaseServiceRoleKey: '',
      public: {
        appEnv: 'production',
        appUrl: 'https://ihss.example.org',
        supabaseUrl: 'https://example.supabase.co',
        supabaseAnonKey: '',
        supabasePublishableKey: '',
      },
    })
    mocks.getCloudflareContext.mockReturnValue({ env: {} })
    mocks.getRateLimitHmacSecret.mockReturnValue(undefined)

    const handler = (await import('../server/api/ready.get')).default as any
    const event = { context: {} }
    const result = await handler(event)

    expect(mocks.setResponseStatus).toHaveBeenCalledWith(event, 503)
    expect(result).toEqual({
      status: 'not_ready',
      service: 'ihss',
      timestamp: expect.any(String),
    })
    expect(JSON.stringify(result)).not.toContain('SUPABASE')
    expect(JSON.stringify(result)).not.toContain('HMAC')
  })
})
