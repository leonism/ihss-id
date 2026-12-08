import { invalidPublicRuntimeConfig, missingRequiredEnv } from '../utils/runtime-env'

export default defineNitroPlugin((nitroApp) => {
  // Check request-scoped runtime config. Cloudflare Worker bindings are not
  // available at module initialization and must never be read from process.env.
  nitroApp.hooks.hook('request', (event) => {
    const config = useRuntimeConfig(event)
    const appEnv = String(config.public.appEnv || 'development')
    const env = {
      NUXT_PUBLIC_APP_URL: String(config.public.appUrl || ''),
      NUXT_PUBLIC_SUPABASE_URL: String(config.public.supabaseUrl || ''),
      NUXT_PUBLIC_SUPABASE_ANON_KEY: String(
        config.public.supabasePublishableKey || config.public.supabaseAnonKey || '',
      ),
    }

    const missing = missingRequiredEnv(env, appEnv)
    if (missing.length > 0) {
      throw createError({
        statusCode: 503,
        statusMessage: `Missing required production configuration: ${missing.join(', ')}`,
      })
    }

    const badPublic = invalidPublicRuntimeConfig(config.public as Record<string, unknown>)
    if (badPublic.length > 0) {
      throw createError({
        statusCode: 500,
        statusMessage: `Invalid public runtime config keys: ${badPublic.join(', ')}`,
      })
    }
  })
})
