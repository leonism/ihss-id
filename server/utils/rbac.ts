import type { H3Event } from 'h3'
import type { AppIdentity } from './identity'
import { isSuperAdminOnlyPermission, permissionsForRole } from './permissions'

function forbidden(): never {
  throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
}

export function requireRole(identity: AppIdentity, roles: string[]) {
  if (!roles.includes(identity.role_name)) forbidden()
}

export function requirePermission(identity: AppIdentity, permission: string) {
  if (isSuperAdminOnlyPermission(permission) && !identity.is_super_admin) forbidden()
  const permissions = permissionsForRole(identity.role_name, identity.is_super_admin)
  if (!permissions.includes(permission)) forbidden()
}

export function requireSuperAdmin(identity: AppIdentity) {
  if (!identity.is_super_admin || identity.role_name !== 'PLATFORM_ADMIN') forbidden()
}

/**
 * Resolve facility visibility through the caller's JWT and the canonical
 * facilities RLS policy. This reuses database assignments/jurisdictions and
 * never trusts an array supplied by an API caller.
 */
export async function requireFacilityScope(event: H3Event, identity: AppIdentity, facilityId: string) {
  if (!facilityId) forbidden()
  if (identity.role_name === 'PLATFORM_ADMIN') return

  const supabase = createSupabaseServerClient(event)
  const { data, error } = await supabase
    .from('facilities')
    .select('id')
    .eq('id', facilityId)
    .maybeSingle()

  if (error || !data) forbidden()
}

/**
 * Kept as a compatibility helper, but scope is now resolved from RLS rather
 * than from an unsourced caller-provided list.
 */
export async function requireAssignedFacility(event: H3Event, identity: AppIdentity, facilityId: string) {
  return requireFacilityScope(event, identity, facilityId)
}
