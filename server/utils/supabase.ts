import { createServerClient, type CookieOptions } from '@supabase/ssr'
import { createClient } from '@supabase/supabase-js'
import type { H3Event } from 'h3'

function cookieOpts(options: Partial<CookieOptions> = {}): CookieOptions {
  const secure = (globalThis as any).process?.env?.NODE_ENV === 'production'
  return {
    httpOnly: true,
    secure,
    sameSite: 'lax',
    path: '/',
    ...options,
  }
}

export function createSupabaseServerClient(event: H3Event) {
  const config = useRuntimeConfig()
  const url = config.public.supabaseUrl
  const anon = config.public.supabaseAnonKey
  if (!url || !anon) throw createError({ statusCode: 500, statusMessage: 'Auth not configured' })

  return createServerClient(url, anon, {
    cookies: {
      get(name: string) {
        return getCookie(event, name)
      },
      set(name: string, value: string, options: CookieOptions) {
        setCookie(event, name, value, cookieOpts(options))
      },
      remove(name: string, options: CookieOptions) {
        deleteCookie(event, name, cookieOpts(options))
      },
    },
  })
}

export function createSupabaseServiceClient() {
  const config = useRuntimeConfig()
  const url = config.public.supabaseUrl
  const key = (globalThis as any).process?.env?.SUPABASE_SERVICE_ROLE_KEY
  if (!url || !key) throw createError({ statusCode: 500, statusMessage: 'Service auth not configured' })
  return createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false },
  })
}

export function createSupabaseAnonClient() {
  const config = useRuntimeConfig()
  const url = config.public.supabaseUrl
  const anon = config.public.supabaseAnonKey
  if (!url || !anon) throw createError({ statusCode: 500, statusMessage: 'Auth not configured' })
  return createClient(url, anon, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  })
}
