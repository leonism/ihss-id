import { createBrowserClient } from '@supabase/ssr'

export default defineNuxtPlugin(() => {
  const config = useRuntimeConfig()
  const url = String(config.public.supabaseUrl || '')
  const key = String(config.public.supabasePublishableKey || config.public.supabaseAnonKey || '')
  if (!url || !key) {
    throw new Error('Supabase browser authentication is not configured.')
  }

  const supabase = createBrowserClient(url, key, {
    auth: {
      flowType: 'pkce',
      detectSessionInUrl: false,
      persistSession: true,
      autoRefreshToken: true,
    },
  })

  return {
    provide: { supabase },
  }
})
