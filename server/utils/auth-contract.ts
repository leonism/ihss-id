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

/**
 * Only the Origin header is authoritative for unsafe browser requests.
 * Referer is deliberately not treated as a substitute.
 */
export function getOrigin(event: H3Event): string | undefined {
  return getHeader(event, 'origin')
}

export function isAllowedOrigin(origin: string | undefined, configuredAppUrl: string): boolean {
  if (!origin || origin === 'null' || !configuredAppUrl) return false

  try {
    const actual = new URL(origin)
    const configured = new URL(configuredAppUrl)

    if (actual.username || actual.password || configured.username || configured.password) return false
    if (actual.origin !== origin) return false
    if (configured.pathname !== '/' || configured.search || configured.hash) return false

    const localHosts = new Set(['localhost', '127.0.0.1', '[::1]'])
    const isLocalDevelopmentOrigin = localHosts.has(actual.hostname) && actual.protocol === 'http:'
    if (actual.protocol !== 'https:' && !isLocalDevelopmentOrigin) return false
    if (configured.protocol !== 'https:' && !(localHosts.has(configured.hostname) && configured.protocol === 'http:')) return false

    return actual.origin === configured.origin
  } catch {
    return false
  }
}

export function requireSameOrigin(event: H3Event) {
  const method = (event.method || 'GET').toUpperCase()
  if (!['POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) return

  const configuredAppUrl = String(useRuntimeConfig(event).public.appUrl || '')
  if (!isAllowedOrigin(getOrigin(event), configuredAppUrl)) {
    fail(event, 403, 'FORBIDDEN', 'Invalid origin.')
  }
}

export function requireCsrfToken(event: H3Event) {
  const method = (event.method || 'GET').toUpperCase()
  if (!['POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) return

  const cookie = getCookie(event, 'ihss_csrf')
  const header = getHeader(event, 'x-csrf-token')
  if (!cookie || !header || cookie !== header) {
    fail(event, 403, 'FORBIDDEN', 'Invalid CSRF token.')
  }
}

export function requireCsrf(event: H3Event) {
  requireSameOrigin(event)
  requireCsrfToken(event)
}

function secureCookieForRequest(event: H3Event): boolean {
  const config = useRuntimeConfig(event)
  if (String(config.public.appEnv || '').toLowerCase() === 'production') return true
  try {
    return new URL(String(config.public.appUrl || '')).protocol === 'https:'
  } catch {
    return false
  }
}

export function setCsrfCookie(event: H3Event) {
  const existing = getCookie(event, 'ihss_csrf')
  const token = existing || crypto.randomUUID().replace(/-/g, '')
  setCookie(event, 'ihss_csrf', token, {
    httpOnly: false,
    secure: secureCookieForRequest(event),
    sameSite: 'lax',
    path: '/',
    maxAge: 60 * 60 * 24 * 7,
  })
  return token
}

export function clearAuthCookies(event: H3Event) {
  deleteCookie(event, 'ihss_csrf', {
    path: '/',
    secure: secureCookieForRequest(event),
    sameSite: 'lax',
  })
}
