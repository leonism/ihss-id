import { constantTimeTokenMatch } from '../../utils/bootstrap-token'

const STAGING_ORIGIN = 'https://ihss-id-staging.gerryleonugroho.workers.dev'
const EXPECTED_EMAIL = 'gerryleonugroho@gmail.com'

export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store, private, max-age=0')
  setHeader(event, 'Pragma', 'no-cache')
  setHeader(event, 'X-Content-Type-Options', 'nosniff')

  if (getMethod(event) !== 'POST') {
    throw createError({ statusCode: 405, statusMessage: 'Method not allowed' })
  }

  const origin = getHeader(event, 'origin')
  if (origin !== STAGING_ORIGIN || getRequestURL(event).origin !== STAGING_ORIGIN) {
    throw createError({ statusCode: 403, statusMessage: 'Forbidden' })
  }

  const cloudflare = (event.context as typeof event.context & {
    cloudflare?: { env?: Record<string, unknown> }
  }).cloudflare
  const env = cloudflare?.env || {}
  const expectedToken = typeof env.IHSS_BOOTSTRAP_TOKEN === 'string' ? env.IHSS_BOOTSTRAP_TOKEN : ''
  const suppliedToken = getHeader(event, 'x-ihss-bootstrap-token') || ''
  if (!constantTimeTokenMatch(expectedToken, suppliedToken)) {
    throw createError({ statusCode: 404, statusMessage: 'Not found' })
  }

  const body = await readBody(event).catch(() => null)
  const email = typeof body?.email === 'string' ? body.email.trim().toLowerCase() : ''
  const password = typeof body?.password === 'string' ? body.password : ''
  const username = typeof body?.username === 'string' ? body.username.trim() : ''
  const fullName = typeof body?.fullName === 'string' ? body.fullName.trim() : ''

  if (
    email !== EXPECTED_EMAIL ||
    password.length < 8 || password.length > 1024 ||
    !/^[a-z0-9._-]{3,40}$/i.test(username) ||
    fullName.length < 3 || fullName.length > 120
  ) {
    throw createError({ statusCode: 400, statusMessage: 'Invalid bootstrap payload' })
  }

  const admin = createSupabaseServiceClient(event)
  const [{ count, error: countError }, { data: role, error: roleError }] = await Promise.all([
    admin.from('users').select('id', { count: 'exact', head: true }),
    admin.from('roles').select('id').eq('role_name', 'PLATFORM_ADMIN').single(),
  ])

  if (countError || roleError || !role) {
    throw createError({ statusCode: 503, statusMessage: 'Bootstrap prerequisites unavailable' })
  }
  if (count !== 0) {
    throw createError({ statusCode: 409, statusMessage: 'Bootstrap is closed because application users already exist' })
  }

  const { data: authUsers, error: authListError } = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 })
  if (authListError) {
    throw createError({ statusCode: 503, statusMessage: 'Auth lookup unavailable' })
  }
  if ((authUsers.users || []).some(user => (user.email || '').toLowerCase() === email)) {
    throw createError({ statusCode: 409, statusMessage: 'An Auth account with this email already exists; manual reconciliation required' })
  }

  const { data: created, error: createErrorResult } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
  })
  if (createErrorResult || !created.user) {
    throw createError({ statusCode: 502, statusMessage: 'Auth account creation failed' })
  }

  const { error: profileError } = await admin.from('users').insert({
    auth_user_id: created.user.id,
    role_id: role.id,
    username,
    full_name: fullName,
    email,
    is_active: true,
    is_super_admin: true,
    is_first_login: true,
  })

  if (profileError) {
    const { error: rollbackError } = await admin.auth.admin.deleteUser(created.user.id)
    if (rollbackError) {
      throw createError({ statusCode: 500, statusMessage: 'Profile creation failed and rollback needs manual review' })
    }
    throw createError({ statusCode: 502, statusMessage: 'Profile creation failed; Auth account rolled back' })
  }

  return { success: true, message: 'Staging super-admin account created. Remove the temporary bootstrap endpoint and token immediately.' }
})
