import { describe, expect, it } from 'vitest'
import {
  buildStagingWorkerConfig,
  PRODUCTION_PROJECT_REF,
  STAGING_RATE_LIMITER_NAME,
  STAGING_WORKER_NAME,
} from '../scripts/prepare-staging-worker-config.mjs'

const base = {
  name: 'ihss',
  vars: { NUXT_PUBLIC_APP_ENV: 'production' },
  services: [{ binding: 'IHSS_RATE_LIMITER', service: 'ihss-rate-limiter' }],
}

const valid = {
  appEnv: 'staging',
  appUrl: 'https://ihss-staging.example.org',
  supabaseUrl: 'https://stagingref.supabase.co',
  anonKey: 'sb_publishable_staging_1234567890',
}

describe('staging Worker config guard', () => {
  it('rewrites the Worker name, env, vars, and binding', () => {
    const config = buildStagingWorkerConfig(base, valid)
    expect(config.name).toBe(STAGING_WORKER_NAME)
    expect(config.vars.NUXT_PUBLIC_APP_ENV).toBe('staging')
    expect(config.vars.NUXT_PUBLIC_SUPABASE_URL).toBe(valid.supabaseUrl)
    expect(config.services).toEqual([
      { binding: 'IHSS_RATE_LIMITER', service: STAGING_RATE_LIMITER_NAME },
    ])
  })

  it('refuses the production Supabase project', () => {
    expect(() => buildStagingWorkerConfig(base, {
      ...valid,
      supabaseUrl: `https://${PRODUCTION_PROJECT_REF}.supabase.co`,
    })).toThrow(/production project/)
  })

  it('refuses a non-staging environment label', () => {
    expect(() => buildStagingWorkerConfig(base, { ...valid, appEnv: 'production' })).toThrow(/staging/)
  })

  it('refuses non-https or non-Supabase targets', () => {
    expect(() => buildStagingWorkerConfig(base, { ...valid, appUrl: 'http://staging.example.org' })).toThrow(/https/)
    expect(() => buildStagingWorkerConfig(base, { ...valid, supabaseUrl: 'https://example.org' })).toThrow(/hosted Supabase/)
  })
})
