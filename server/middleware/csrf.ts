import { requireCsrf, setCsrfCookie } from '../utils/auth-contract'

const CSRF_EXEMPT = new Set([
  '/api/v1/auth/login',
  '/api/v1/auth/password/forgot',
  '/api/v1/auth/password/reset',
])

export default defineEventHandler((event) => {
  const path = getRequestURL(event).pathname
  // Always ensure CSRF cookie exists for browser clients.
  if (path.startsWith('/api/')) setCsrfCookie(event)
  if (!path.startsWith('/api/v1/')) return
  if (CSRF_EXEMPT.has(path)) return
  requireCsrf(event)
})
