import { requireCsrfToken, requireSameOrigin, setCsrfCookie } from '../utils/auth-contract'

const CSRF_TOKEN_EXEMPT = new Set([
  '/api/v1/auth/login',
  '/api/v1/auth/password/forgot',
  '/api/v1/auth/password/reset',
  // The one-time invite proof is the CSRF token; strict Origin checking still applies.
  '/api/v1/auth/invite/accept',
])

export default defineEventHandler((event) => {
  const path = getRequestURL(event).pathname

  // Establish the readable anti-CSRF cookie for browser clients.
  if (path.startsWith('/api/')) setCsrfCookie(event)
  if (!path.startsWith('/api/v1/')) return

  const method = (event.method || 'GET').toUpperCase()
  if (!['POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) return

  // Origin validation applies to every unsafe route, including token-exempt
  // unauthenticated flows. Exemptions never disable same-origin protection.
  requireSameOrigin(event)
  if (!CSRF_TOKEN_EXEMPT.has(path)) requireCsrfToken(event)
})
