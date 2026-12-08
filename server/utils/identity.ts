import type { H3Event } from 'h3'
import type { SupabaseClient } from '@supabase/supabase-js'
import { requireSuperAdminMfa } from './mfa'
import { permissionsForRole } from './permissions'

export type AppIdentity = {
  id: string
  auth_user_id: string
  username: string
  full_name: string
  email: string
  role_id: string
  role_name: string
  facility_id: string | null
  region_id: string | null
  is_super_admin: boolean
  is_first_login: boolean
  is_active: boolean
}

export type SessionSummary = {
  user: {
    id: string
    username: string
    full_name: string
    role_id: string
    role_name: string
    facility_id: string | null
    region_id: string | null
    is_super_admin: boolean
  }
  permissions: string[]
  is_first_login: boolean
  mfa_required: boolean
}

type RequireIdentityOpts = {
  allowMfaPending?: boolean
  allowFirstLogin?: boolean
  supabase?: SupabaseClient
  authUserId?: string
}

export function toSessionSummary(identity: AppIdentity, mfaRequired = false): SessionSummary {
  const restricted = identity.is_first_login || mfaRequired
  return {
    user: {
      id: identity.id,
      username: identity.username,
      full_name: identity.full_name,
      role_id: identity.role_id,
      role_name: identity.role_name,
      facility_id: identity.facility_id,
      region_id: identity.region_id,
      is_super_admin: identity.is_super_admin,
    },
    permissions: restricted ? ['auth.session'] : permissionsForRole(identity.role_name, identity.is_super_admin),
    is_first_login: identity.is_first_login,
    mfa_required: mfaRequired,
  }
}

export async function requireIdentity(event: H3Event, opts: RequireIdentityOpts = {}): Promise<AppIdentity> {
  const supabase = opts.supabase || createSupabaseServerClient(event)
  let authUserId = opts.authUserId
  if (!authUserId) {
    const { data: { user }, error: authError } = await supabase.auth.getUser()
    if (authError || !user) {
      throw createError({ statusCode: 401, statusMessage: 'UNAUTHENTICATED', data: { code: 'UNAUTHENTICATED' } })
    }
    authUserId = user.id
  }

  const { data, error } = await supabase
    .from('users')
    .select('id, auth_user_id, email, username, full_name, facility_id, region_id, role_id, is_active, is_first_login, is_super_admin, roles!inner(role_name)')
    .eq('auth_user_id', authUserId)
    .maybeSingle()

  if (error || !data) {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  }

  const roleName = (data as any).roles?.role_name
  if (!data.is_active) throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  if (!roleName) throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  if (data.is_super_admin && roleName !== 'PLATFORM_ADMIN') {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  }

  const identity: AppIdentity = {
    id: data.id,
    auth_user_id: data.auth_user_id,
    email: data.email,
    username: data.username,
    full_name: data.full_name,
    role_id: data.role_id,
    role_name: roleName,
    facility_id: data.facility_id,
    region_id: data.region_id,
    is_active: data.is_active,
    is_first_login: data.is_first_login,
    is_super_admin: !!data.is_super_admin,
  }

  if (identity.is_first_login && !opts.allowFirstLogin) {
    throw createError({ statusCode: 403, statusMessage: 'FIRST_LOGIN_REQUIRED', data: { code: 'FORBIDDEN', message: 'Password change required.' } })
  }

  if (!opts.allowMfaPending) {
    await requireSuperAdminMfa(event, identity, supabase)
  }

  return identity
}

export function assertRole(identity: AppIdentity, roles: string[]) {
  if (!roles.includes(identity.role_name)) {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  }
}
