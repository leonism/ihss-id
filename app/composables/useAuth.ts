export type AuthUser = {
  appUserId: string
  authUserId: string
  email: string
  username: string
  fullName: string
  roleName: string
  facilityId: string | null
  regionId: string | null
  isActive: boolean
  isFirstLogin: boolean
  isSuperAdmin: boolean
}

export const useAuthUser = () => useState<AuthUser | null>('auth-user', () => null)

export async function fetchCurrentUser() {
  const user = useAuthUser()
  try {
    const headers = import.meta.server ? useRequestHeaders(['cookie']) : undefined
    const res = await $fetch<{ success: boolean; data: { user: AuthUser } }>('/api/v1/me', { headers })
    user.value = res.data.user
    return user.value
  } catch {
    user.value = null
    return null
  }
}

export async function logout() {
  await $fetch('/api/v1/auth/logout', { method: 'POST' }).catch(() => {})
  useAuthUser().value = null
  await navigateTo('/login')
}
