import type { H3Event } from 'h3'

export type ApiMeta = { request_id: string; timestamp: string }

export function requestId(event: H3Event): string {
  const incoming = getHeader(event, 'x-request-id')
  if (incoming && /^[A-Za-z0-9_-]{8,64}$/.test(incoming)) return incoming
  return `req_${crypto.randomUUID()}`
}

export function meta(event: H3Event): ApiMeta {
  return { request_id: requestId(event), timestamp: new Date().toISOString() }
}

export function ok<T>(event: H3Event, data: T, statusCode = 200) {
  setResponseStatus(event, statusCode)
  return { success: true, data, meta: meta(event) }
}

export function fail(event: H3Event, statusCode: number, code: string, message: string, details?: unknown): never {
  throw createError({
    statusCode,
    statusMessage: code,
    data: {
      success: false,
      error: { code, message, ...(details === undefined ? {} : { details }) },
      meta: meta(event),
    },
  })
}

export function getOrigin(event: H3Event): string | undefined {
  const origin = getHeader(event, 'origin')
  if (origin) return origin
  const referer = getHeader(event, 'referer')
  if (!referer) return undefined
  try { return new URL(referer).origin } catch { return undefined }
}

export function isAllowedOrigin(origin: string | undefined, configuredAppUrl: string): boolean {
  const configured = String(configuredAppUrl || '').replace(/\/$/, '')
  if (!configured) return true
  if (!origin) return false
  try { return new URL(origin).origin === configured } catch { return false }
}

export function requireCsrf(event: H3Event) {
  const method = (event.method || 'GET').toUpperCase()
  if (!['POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) return
  const cookie = getCookie(event, 'ihss_csrf')
  const header = getHeader(event, 'x-csrf-token')
  if (!cookie || !header || cookie !== header) {
    fail(event, 403, 'FORBIDDEN', 'Invalid CSRF token.')
  }
  const configured = String((useRuntimeConfig().public.appUrl || '')).replace(/\/$/, '')
  if (!isAllowedOrigin(getOrigin(event), configured)) {
    fail(event, 403, 'FORBIDDEN', 'Invalid origin.')
  }
}

export function setCsrfCookie(event: H3Event) {
  const existing = getCookie(event, 'ihss_csrf')
  const token = existing || crypto.randomUUID().replace(/-/g, '')
  const secure = (globalThis as any).process?.env?.NODE_ENV === 'production'
  setCookie(event, 'ihss_csrf', token, {
    httpOnly: false,
    secure,
    sameSite: 'lax',
    path: '/',
    maxAge: 60 * 60 * 24 * 7,
  })
  return token
}

export function clearAuthCookies(event: H3Event) {
  const secure = (globalThis as any).process?.env?.NODE_ENV === 'production'
  // Supabase SSR cookie names are managed by client; also clear canonical names.
  deleteCookie(event, 'ihss_csrf', { path: '/', secure, sameSite: 'lax' })
}
