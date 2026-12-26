const PUBLIC_PATHS = new Set(['/login', '/', '/forgot-password', '/reset-password', '/auth/callback'])

export default defineNuxtRouteMiddleware(async (to) => {
  if (to.path.startsWith('/api/') || to.path.startsWith('/_nuxt')) return
  const session = useAuthSession()
  if (!session.value) await fetchCurrentUser()

  const isPublic = PUBLIC_PATHS.has(to.path)
  if (!session.value) {
    if (!isPublic) return navigateTo('/login')
    return
  }

  if (session.value.is_first_login && to.path !== '/change-password') {
    return navigateTo('/change-password')
  }
  if (session.value.user.is_super_admin && session.value.mfa_required && to.path !== '/mfa') {
    return navigateTo('/mfa')
  }
  if (session.value.user.is_super_admin && !session.value.mfa_required && to.path === '/mfa') {
    if (session.value.is_first_login) return navigateTo('/change-password')
    return navigateTo('/dashboard')
  }
  // Page guards improve navigation UX; API permission checks and database RLS remain authoritative.
  if ((to.path === '/reference-data' || to.path.startsWith('/reference-data/'))
    && !session.value.permissions.includes('reference.read')) {
    return navigateTo('/dashboard')
  }
  if ((to.path === '/equipment' || to.path.startsWith('/equipment/'))
    && !session.value.permissions.includes('equipment.read')) {
    return navigateTo('/dashboard')
  }
  if ((to.path === '/distributions' || to.path.startsWith('/distributions/'))
    && !session.value.permissions.includes('distribution.read')) {
    return navigateTo('/dashboard')
  }
  if ((to.path === '/functional-tests' || to.path.startsWith('/functional-tests/'))
    && !session.value.permissions.includes('test.read')) return navigateTo('/dashboard')
  if ((to.path === '/trainings' || to.path.startsWith('/trainings/'))
    && !session.value.permissions.includes('training.read')) return navigateTo('/dashboard')
  if ((to.path === '/handovers' || to.path.startsWith('/handovers/'))
    && !session.value.permissions.includes('handover.read')) return navigateTo('/dashboard')
  if ((to.path === '/tickets' || to.path.startsWith('/tickets/'))
    && !session.value.permissions.includes('ticket.read')) return navigateTo('/dashboard')
  if ((to.path === '/maintenance' || to.path.startsWith('/maintenance/'))
    && !session.value.permissions.includes('pm.read')) return navigateTo('/dashboard')
  if ((to.path === '/downtime' || to.path.startsWith('/downtime/'))
    && !session.value.permissions.includes('downtime.read')) return navigateTo('/dashboard')
  // The API enforces user.read on every call; this guard stops an unauthorized
  // user from rendering the administration shell during server-side navigation.
  if ((to.path === '/admin' || to.path.startsWith('/admin/'))
    && !session.value.permissions.includes('user.read')) {
    return navigateTo('/dashboard')
  }
  if (isPublic && to.path === '/login') return navigateTo('/dashboard')
})
