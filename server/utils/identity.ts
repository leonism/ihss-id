import type { H3Event } from 'h3'

export type AppIdentity = {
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

export async function requireIdentity(event: H3Event, opts: { allowMfaPending?: boolean } = {}): Promise<AppIdentity> {
  const supabase = createSupabaseServerClient(event)
  const { data: { user }, error: authError } = await supabase.auth.getUser()
  if (authError || !user) {
    throw createError({ statusCode: 401, statusMessage: 'Unauthenticated' })
  }

  const { data, error } = await supabase
    .from('users')
    .select('id, auth_user_id, email, username, full_name, facility_id, region_id, is_active, is_first_login, is_super_admin, roles!inner(role_name)')
    .eq('auth_user_id', user.id)
    .maybeSingle()

  if (error || !data) {
    throw createError({ statusCode: 403, statusMessage: 'Identity not provisioned' })
  }

  const roleName = (data as any).roles?.role_name
  if (!data.is_active) throw createError({ statusCode: 403, statusMessage: 'Account inactive' })
  if (!roleName) throw createError({ statusCode: 403, statusMessage: 'Role missing' })
  if (data.is_super_admin && roleName !== 'PLATFORM_ADMIN') {
    throw createError({ statusCode: 403, statusMessage: 'Identity invalid' })
  }

  const identity: AppIdentity = {
    appUserId: data.id,
    authUserId: data.auth_user_id,
    email: data.email,
    username: data.username,
    fullName: data.full_name,
    roleName,
    facilityId: data.facility_id,
    regionId: data.region_id,
    isActive: data.is_active,
    isFirstLogin: data.is_first_login,
    isSuperAdmin: !!data.is_super_admin,
  }

  if (!opts.allowMfaPending) {
    await requireSuperAdminMfa(event, identity)
  }

  return identity
}

export function assertRole(identity: AppIdentity, roles: string[]) {
  if (!roles.includes(identity.roleName)) {
    throw createError({ statusCode: 403, statusMessage: 'Forbidden' })
  }
}
