import { createServerClient, type CookieOptions } from '@supabase/ssr'
import { createClient } from '@supabase/supabase-js'
import type { H3Event } from 'h3'

type CloudflareRuntimeEnv = {
  SUPABASE_SERVICE_ROLE_KEY?: string
  SUPABASE_SECRET_KEY?: string
}

function cloudflareEnv(event: H3Event): CloudflareRuntimeEnv {
  const context = event.context as typeof event.context & {
    cloudflare?: { env?: CloudflareRuntimeEnv }
  }
  return context.cloudflare?.env || {}
}

function cookieOptions(event: H3Event, options: Partial<CookieOptions> = {}): CookieOptions {
  const config = useRuntimeConfig(event)
  let appIsHttps = false
  try {
    appIsHttps = new URL(String(config.public.appUrl || '')).protocol === 'https:'
  } catch {
    appIsHttps = false
  }

  const secure = String(config.public.appEnv || '').toLowerCase() === 'production' || appIsHttps
  return {
    ...options,
    httpOnly: true,
    secure,
    sameSite: 'lax',
    path: '/',
  }
}

export function createSupabaseServerClient(event: H3Event) {
  const config = useRuntimeConfig(event)
  const url = config.public.supabaseUrl
  const key = config.public.supabasePublishableKey || config.public.supabaseAnonKey
  if (!url || !key) throw createError({ statusCode: 503, statusMessage: 'Auth not configured' })

  return createServerClient(url, key, {
    cookies: {
      getAll() {
        return Object.entries(parseCookies(event)).map(([name, value]) => ({ name, value }))
      },
      setAll(cookiesToSet, responseHeaders) {
        for (const { name, value, options } of cookiesToSet) {
          setCookie(event, name, value, cookieOptions(event, options))
        }
        if (responseHeaders) {
          for (const [name, value] of Object.entries(responseHeaders)) {
            setHeader(event, name, value)
          }
        }
      },
    },
  })
}

export function createSupabaseServiceClient(event: H3Event) {
  const config = useRuntimeConfig(event)
  const url = config.public.supabaseUrl
  const env = cloudflareEnv(event)
  const key = config.supabaseServiceRoleKey || env.SUPABASE_SECRET_KEY || env.SUPABASE_SERVICE_ROLE_KEY
  if (!url || !key) throw createError({ statusCode: 503, statusMessage: 'Service auth not configured' })
  return createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  })
}

export function createSupabaseAnonClient(event: H3Event) {
  const config = useRuntimeConfig(event)
  const url = config.public.supabaseUrl
  const key = config.public.supabasePublishableKey || config.public.supabaseAnonKey
  if (!url || !key) throw createError({ statusCode: 503, statusMessage: 'Auth not configured' })
  return createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  })
}
