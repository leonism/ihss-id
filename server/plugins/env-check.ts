import { missingRequiredEnv } from '../utils/runtime-env'

export default defineNitroPlugin(() => {
  const config = useRuntimeConfig()
  const env = (globalThis as any).process?.env || {}
  const appEnv = String(config.public.appEnv || env.NUXT_PUBLIC_APP_ENV || 'development')
  const missing = missingRequiredEnv(env, appEnv)
  if (missing.length > 0) {
    // Do not print values.
    throw new Error(`Missing required production environment variables: ${missing.join(', ')}`)
  }
})
