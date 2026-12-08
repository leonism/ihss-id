import { describe, expect, it } from 'vitest'
import { missingRequiredEnv } from '../server/utils/runtime-env'

describe('missingRequiredEnv', () => {
  it('returns missing required vars in production', () => {
    expect(missingRequiredEnv({}, 'production')).toEqual([
      'NUXT_PUBLIC_SUPABASE_URL',
      'NUXT_PUBLIC_SUPABASE_ANON_KEY',
    ])
  })

  it('returns empty when production vars are present', () => {
    expect(
      missingRequiredEnv(
        {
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
