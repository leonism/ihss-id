const PUBLIC_PATHS = new Set(['/login', '/'])

export default defineNuxtRouteMiddleware(async (to) => {
  if (to.path.startsWith('/api/') || to.path.startsWith('/_nuxt')) return
  const user = useAuthUser()
  if (!user.value) await fetchCurrentUser()

  const isPublic = PUBLIC_PATHS.has(to.path)
  if (!user.value) {
    if (!isPublic) return navigateTo('/login')
    return
  }

  if (user.value.isFirstLogin && to.path !== '/change-password') {
    return navigateTo('/change-password')
  }
  if (user.value.isSuperAdmin && to.path === '/mfa') return
  if (isPublic && to.path === '/login') return navigateTo('/dashboard')
})
