import type { AppIdentity } from './identity'

export function requireRole(identity: AppIdentity, roles: string[]) {
  if (!roles.includes(identity.roleName)) {
    throw createError({ statusCode: 403, statusMessage: 'Forbidden' })
  }
}

export function requireSuperAdmin(identity: AppIdentity) {
  if (!identity.isSuperAdmin || identity.roleName !== 'PLATFORM_ADMIN') {
    throw createError({ statusCode: 403, statusMessage: 'Forbidden' })
  }
}

export function requireFacilityScope(identity: AppIdentity, facilityId: string) {
  if (identity.roleName === 'PLATFORM_ADMIN' || identity.roleName === 'KEMENKES') return
  if (identity.roleName === 'FACILITY_ADMIN') {
    if (!identity.facilityId || identity.facilityId !== facilityId) throw createError({ statusCode: 403, statusMessage: 'Forbidden' })
    return
  }
  // Field engineer/dinas scope requires DB assignment/jurisdiction check in real query.
  throw createError({ statusCode: 403, statusMessage: 'Forbidden' })
}
