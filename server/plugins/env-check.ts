import { missingRequiredEnv } from '../utils/runtime-env'

export default defineNitroPlugin(() => {
  const config = useRuntimeConfig()
  const appEnv = String(config.public.appEnv || process.env.NUXT_PUBLIC_APP_ENV || 'development')
  const missing = missingRequiredEnv(process.env, appEnv)
  if (missing.length > 0) {
    // Do not print values.
    throw new Error(`Missing required production environment variables: ${missing.join(', ')}`)
  }
})
