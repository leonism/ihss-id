#!/usr/bin/env node
// Rewrite the Nitro-generated Worker config for the isolated staging Worker.
// Fails closed on any production name or production Supabase project reference.
import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

export const PRODUCTION_PROJECT_REF = 'uitozuuuvypkqdnslsij'
export const PRODUCTION_WORKER_NAME = 'ihss'
export const STAGING_WORKER_NAME = 'ihss-staging'
export const STAGING_RATE_LIMITER_NAME = 'ihss-rate-limiter-staging'
export const STAGING_APP_ENV = 'staging'

export function buildStagingWorkerConfig(base, options) {
  const errors = []

  if (options.appEnv !== STAGING_APP_ENV) {
    errors.push(`appEnv must be "${STAGING_APP_ENV}"`)
  }

  let appUrl
  try {
    appUrl = new URL(options.appUrl)
    if (appUrl.protocol !== 'https:') errors.push('appUrl must use https')
  } catch {
    errors.push('appUrl must be a valid URL')
  }

  let supabaseUrl
  try {
    supabaseUrl = new URL(options.supabaseUrl)
    if (supabaseUrl.protocol !== 'https:') errors.push('supabaseUrl must use https')
    if (!supabaseUrl.hostname.endsWith('.supabase.co')) errors.push('supabaseUrl must be a hosted Supabase project')
    if (supabaseUrl.hostname.includes(PRODUCTION_PROJECT_REF)) {
      errors.push('supabaseUrl points at the production project')
    }
  } catch {
    errors.push('supabaseUrl must be a valid URL')
  }

  if (!options.anonKey || options.anonKey.length < 20) {
    errors.push('anonKey is missing or implausible')
  }

  if (errors.length > 0) {
    throw new Error(`Refusing to build staging config: ${errors.join('; ')}`)
  }

  const services = Array.isArray(base.services) ? [...base.services] : []
  const bindingIndex = services.findIndex(service => service?.binding === 'IHSS_RATE_LIMITER')
  const binding = { binding: 'IHSS_RATE_LIMITER', service: STAGING_RATE_LIMITER_NAME }
  if (bindingIndex === -1) services.push(binding)
  else services[bindingIndex] = binding

  const config = {
    ...base,
    name: STAGING_WORKER_NAME,
    vars: {
      ...(base.vars || {}),
      NUXT_PUBLIC_APP_ENV: STAGING_APP_ENV,
      NUXT_PUBLIC_APP_URL: options.appUrl,
      NUXT_PUBLIC_SUPABASE_URL: options.supabaseUrl,
      NUXT_PUBLIC_SUPABASE_ANON_KEY: options.anonKey,
    },
    services,
  }

  const serialized = JSON.stringify(config)
  if (serialized.includes(PRODUCTION_PROJECT_REF)) {
    throw new Error('Refusing to build staging config: production Supabase project reference present')
  }
  if (config.name !== STAGING_WORKER_NAME) {
    throw new Error('Refusing to build staging config: unexpected Worker name')
  }

  return config
}

function main() {
  const basePath = '.output/server/wrangler.json'
  const base = JSON.parse(readFileSync(basePath, 'utf8'))
  const config = buildStagingWorkerConfig(base, {
    appEnv: process.env.STAGING_APP_ENV || STAGING_APP_ENV,
    appUrl: process.env.STAGING_APP_URL || '',
    supabaseUrl: process.env.STAGING_SUPABASE_URL || '',
    anonKey: process.env.STAGING_SUPABASE_ANON_KEY || '',
  })
  writeFileSync(basePath, `${JSON.stringify(config, null, 2)}\n`)
  console.log(`Staging Worker config written: ${config.name} -> ${STAGING_RATE_LIMITER_NAME}`)
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main()
