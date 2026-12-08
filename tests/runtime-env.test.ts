import { describe, expect, it } from 'vitest'
import { exposedServerOnlyEnv, invalidPublicRuntimeConfig, missingRequiredEnv } from '../server/utils/runtime-env'

describe('missingRequiredEnv', () => {
  it('returns missing required vars in production', () => {
    expect(missingRequiredEnv({}, 'production')).toEqual([
      'NUXT_PUBLIC_APP_URL',
      'NUXT_PUBLIC_SUPABASE_URL',
      'NUXT_PUBLIC_SUPABASE_ANON_KEY',
    ])
  })

  it('returns empty when production vars are present', () => {
    expect(
      missingRequiredEnv(
        {
          NUXT_PUBLIC_APP_URL: 'https://ihss.example.org',
          NUXT_PUBLIC_SUPABASE_URL: 'https://example.supabase.co',
          NUXT_PUBLIC_SUPABASE_ANON_KEY: 'anon',
        },
        'production',
      ),
    ).toEqual([])
  })

  it('does not require production vars outside production', () => {
    expect(missingRequiredEnv({}, 'development')).toEqual([])
  })
})

describe('exposedServerOnlyEnv', () => {
  it('flags server-only secrets exposed as public env names', () => {
    expect(exposedServerOnlyEnv({ NUXT_PUBLIC_SUPABASE_SERVICE_ROLE_KEY: 'secret' })).toEqual([
      'SUPABASE_SERVICE_ROLE_KEY',
    ])
  })

  it('ignores empty values', () => {
    expect(exposedServerOnlyEnv({ NUXT_PUBLIC_SUPABASE_DB_URL: '' })).toEqual([])
  })
})

describe('invalidPublicRuntimeConfig', () => {
  it('rejects secret-like public runtime keys', () => {
    expect(invalidPublicRuntimeConfig({ supabaseServiceRoleKey: 'x', appUrl: 'ok' })).toEqual([
      'supabaseServiceRoleKey',
    ])
  })
})
