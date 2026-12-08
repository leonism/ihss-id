import type { AppIdentity } from './identity'
import { permissionsForRole } from './permissions'

export function requireRole(identity: AppIdentity, roles: string[]) {
  if (!roles.includes(identity.role_name)) {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  }
}

export function requirePermission(identity: AppIdentity, permission: string) {
  const perms = permissionsForRole(identity.role_name)
  if (!perms.includes(permission)) {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  }
}

export function requireSuperAdmin(identity: AppIdentity) {
  if (!identity.is_super_admin || identity.role_name !== 'PLATFORM_ADMIN') {
    throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
  }
}

export function requireFacilityScope(identity: AppIdentity, facilityId: string) {
  if (identity.role_name === 'PLATFORM_ADMIN' || identity.role_name === 'KEMENKES') return
  if (identity.role_name === 'FACILITY_ADMIN') {
    if (!identity.facility_id || identity.facility_id !== facilityId) throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
    return
  }
  // Field engineer/dinas scope requires DB assignment/jurisdiction check in real query.
  throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
}

export function requireAssignedFacility(identity: AppIdentity, facilityId: string, activeAssignedFacilityIds: string[]) {
  if (identity.role_name === 'PLATFORM_ADMIN' || identity.role_name === 'KEMENKES') return
  if (identity.role_name === 'FACILITY_ADMIN') return requireFacilityScope(identity, facilityId)
  if (identity.role_name === 'FIELD_ENGINEER') {
    if (!activeAssignedFacilityIds.includes(facilityId)) {
      throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
    }
    return
  }
  if (identity.role_name === 'DINAS_KESEHATAN') {
    // Jurisdiction resolved separately; caller must pass only facilities inside jurisdiction.
    if (!activeAssignedFacilityIds.includes(facilityId)) {
      throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
    }
    return
  }
  throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN' } })
}
