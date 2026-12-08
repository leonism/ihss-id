import { exposedServerOnlyEnv, invalidPublicRuntimeConfig, missingRequiredEnv } from '../utils/runtime-env'

export default defineNitroPlugin(() => {
  const config = useRuntimeConfig()
  const env = ((globalThis as any).process?.env || {}) as Record<string, string | undefined>
  const appEnv = String(config.public.appEnv || env.NUXT_PUBLIC_APP_ENV || env.APP_ENV || 'development')
  const missing = missingRequiredEnv(env, appEnv)
  if (missing.length > 0) {
    // Do not print values.
    throw new Error(`Missing required production environment variables: ${missing.join(', ')}`)
  }

  const exposed = exposedServerOnlyEnv(env)
  if (exposed.length > 0) {
    throw new Error(`Server-only environment variables exposed as public: ${exposed.join(', ')}`)
  }

  const badPublic = invalidPublicRuntimeConfig(config.public as Record<string, unknown>)
  if (badPublic.length > 0) {
    throw new Error(`Invalid public runtime config keys: ${badPublic.join(', ')}`)
  }
})
