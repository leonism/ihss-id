import { describe, expect, it } from 'vitest'
import { getRuntimeReadinessIssues, type RuntimeReadinessInput } from '../server/utils/runtime-readiness'

const readyInput: RuntimeReadinessInput = {
  appEnv: 'production',
  appUrl: 'https://ihss.example.org',
  supabaseUrl: 'https://example.supabase.co',
  supabasePublishableKeyPresent: true,
  supabaseServiceKeyPresent: true,
  rateLimitHmacSecretLength: 48,
  rateLimiterBindingAvailable: true,
  publicRuntimeKeys: ['appEnv', 'appUrl', 'supabaseUrl', 'supabasePublishableKey'],
}

describe('getRuntimeReadinessIssues', () => {
  it('accepts a fully configured production runtime', () => {
    expect(getRuntimeReadinessIssues(readyInput)).toEqual([])
  })

  it('accepts staging when all production-equivalent bindings are present', () => {
    expect(getRuntimeReadinessIssues({ ...readyInput, appEnv: 'staging' })).toEqual([])
  })

  it('keeps local development usable without production bindings', () => {
    expect(getRuntimeReadinessIssues({
      appEnv: 'development',
      appUrl: 'http://localhost:3000',
      supabaseUrl: '',
      supabasePublishableKeyPresent: false,
      supabaseServiceKeyPresent: false,
      rateLimitHmacSecretLength: 0,
      rateLimiterBindingAvailable: false,
      publicRuntimeKeys: ['appEnv', 'appUrl'],
    })).toEqual([])
  })

  it('fails closed for each missing production dependency', () => {
    expect(getRuntimeReadinessIssues({
      ...readyInput,
      supabasePublishableKeyPresent: false,
      supabaseServiceKeyPresent: false,
      rateLimitHmacSecretLength: 8,
      rateLimiterBindingAvailable: false,
    })).toEqual([
      'SUPABASE_PUBLIC_KEY_MISSING',
      'SUPABASE_SERVER_KEY_MISSING',
      'RATE_LIMIT_HMAC_SECRET_INVALID',
      'RATE_LIMITER_BINDING_MISSING',
    ])
  })

  it('rejects non-HTTPS or non-origin app URLs and invalid Supabase URLs', () => {
    expect(getRuntimeReadinessIssues({
      ...readyInput,
      appUrl: 'http://ihss.example.org',
      supabaseUrl: 'not-a-url',
    })).toEqual(['APP_URL_INVALID', 'SUPABASE_URL_INVALID'])
  })

  it('rejects secret-like public runtime config keys', () => {
    expect(getRuntimeReadinessIssues({
      ...readyInput,
      publicRuntimeKeys: [...readyInput.publicRuntimeKeys, 'supabaseServiceRoleKey'],
    })).toContain('PUBLIC_RUNTIME_SECRET_KEY')
  })

  it('rejects an unsupported deployment environment', () => {
    expect(getRuntimeReadinessIssues({ ...readyInput, appEnv: 'prod' })).toEqual(['APP_ENV_UNSUPPORTED'])
  })
})
