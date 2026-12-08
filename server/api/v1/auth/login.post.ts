function looksLikeEmail(v: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v)
}

export default defineEventHandler(async (event) => {
  const ip = getRequestIP(event, { xForwardedFor: true }) || 'unknown'
  if (!rateLimit(`login:${ip}`, 10, 15 * 60 * 1000)) {
    throw createError({ statusCode: 429, statusMessage: 'Too many attempts' })
  }

  const body = await readBody(event).catch(() => null)
  const identifier = typeof body?.identifier === 'string' ? body.identifier.trim() : ''
  const password = typeof body?.password === 'string' ? body.password : ''
  if (!identifier || !password || identifier.length > 200 || password.length > 200) {
    throw createError({ statusCode: 400, statusMessage: 'Invalid credentials' })
  }

  let email = identifier.toLowerCase()

  if (!looksLikeEmail(identifier)) {
    // Trusted server-side lookup. Never reveal whether identifier exists.
    const admin = createSupabaseServiceClient()
    const { data } = await admin
      .from('users')
      .select('email, is_active')
      .eq('username', identifier)
      .maybeSingle()
    if (!data?.email || !data.is_active) {
      // generic error (no enumeration)
      throw createError({ statusCode: 401, statusMessage: 'Invalid identifier or password' })
    }
    email = String(data.email).toLowerCase()
  }

  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase.auth.signInWithPassword({ email, password })
  if (error || !data.session) {
    throw createError({ statusCode: 401, statusMessage: 'Invalid identifier or password' })
  }

  // Resolve app identity (also enforces active/mapped/role checks)
  const identity = await requireIdentity(event, { allowMfaPending: true })

  return {
    success: true,
    data: {
      user: identity,
      requiresPasswordChange: identity.isFirstLogin,
      requiresMfa: identity.isSuperAdmin,
    },
    meta: { request_id: crypto.randomUUID(), timestamp: new Date().toISOString() },
  }
})
