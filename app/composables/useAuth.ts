export type AuthUser = {
  id: string
  username: string
  full_name: string
  role_id?: string
  role_name: string
  facility_id: string | null
  region_id: string | null
  is_super_admin: boolean
}

export type AuthSession = {
  user: AuthUser
  permissions: string[]
  is_first_login: boolean
  mfa_required: boolean
}

export const useAuthSession = () => useState<AuthSession | null>('auth-session', () => null)
export const useAuthUser = () => computed(() => useAuthSession().value?.user || null)

export async function fetchCurrentUser() {
  const session = useAuthSession()
  try {
    const headers = import.meta.server ? useRequestHeaders(['cookie']) : undefined
    const res = await $fetch<{ success: boolean; data: AuthSession }>('/api/v1/auth/session', { headers })
    session.value = res.data
    return session.value
  } catch {
    session.value = null
    return null
  }
}

export async function logout() {
  await $fetch('/api/v1/auth/logout', { method: 'POST', headers: { 'x-csrf-token': useCookie('ihss_csrf').value || '' } }).catch(() => {})
  useAuthSession().value = null
  await navigateTo('/login')
}
