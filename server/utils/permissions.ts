const SUPER_ADMIN_ONLY_PERMISSIONS = new Set([
  'user.role.assign',
  'config.manage',
  'audit.export',
])

export const ROLE_PERMISSIONS: Record<string, string[]> = {
  FACILITY_ADMIN: ['auth.session', 'profile.update', 'dashboard.read', 'equipment.read', 'ticket.create', 'ticket.read', 'ticket.message', 'pm.read', 'pm.complete', 'distribution.read', 'distribution.receipt.confirm', 'notification.read', 'notification.update', 'handover.read', 'downtime.read', 'training.read', 'test.read', 'reference.read', 'report.read', 'guidance.read'],
  FIELD_ENGINEER: ['auth.session', 'profile.update', 'dashboard.read', 'equipment.read', 'test.read', 'test.record', 'training.read', 'training.schedule', 'training.record', 'handover.read', 'pm.read', 'pm.complete', 'distribution.read', 'downtime.read', 'notification.read', 'notification.update', 'reference.read', 'guidance.read'],
  PLATFORM_ADMIN: ['auth.session', 'profile.update', 'dashboard.read', 'equipment.read', 'equipment.create', 'equipment.update', 'equipment.status.transition', 'distribution.read', 'distribution.create', 'distribution.update', 'distribution.receipt.confirm', 'test.read', 'test.record', 'test.verify', 'training.read', 'training.schedule', 'training.record', 'training.verify', 'handover.read', 'handover.manage', 'handover.complete', 'ticket.read', 'ticket.progress', 'ticket.resolve', 'downtime.read', 'pm.read', 'pm.complete', 'notification.read', 'notification.update', 'reference.read', 'facility.manage', 'category.manage', 'user.read', 'user.create', 'user.update', 'user.deactivate', 'user.scope.assign', 'report.read', 'report.export', 'guidance.read', 'guidance.manage', 'user.role.assign', 'config.manage', 'audit.export'],
  DINAS_KESEHATAN: ['auth.session', 'profile.update', 'dashboard.read', 'equipment.read', 'distribution.read', 'test.read', 'training.read', 'handover.read', 'ticket.read', 'downtime.read', 'pm.read', 'notification.read', 'notification.update', 'reference.read', 'report.read', 'report.export', 'guidance.read'],
  KEMENKES: ['auth.session', 'profile.update', 'dashboard.read', 'equipment.read', 'distribution.read', 'test.read', 'training.read', 'handover.read', 'ticket.read', 'downtime.read', 'pm.read', 'notification.read', 'notification.update', 'audit.read', 'reference.read', 'report.read', 'report.export', 'guidance.read'],
}

export function isSuperAdminOnlyPermission(permission: string): boolean {
  return SUPER_ADMIN_ONLY_PERMISSIONS.has(permission)
}

export function permissionsForRole(roleName: string, isSuperAdmin = false): string[] {
  const permissions = ROLE_PERMISSIONS[roleName] ? [...ROLE_PERMISSIONS[roleName]] : ['auth.session']
  const effective = permissions.filter(permission => isSuperAdmin || !SUPER_ADMIN_ONLY_PERMISSIONS.has(permission))
  if (roleName === 'PLATFORM_ADMIN' && isSuperAdmin) effective.push('audit.read')
  return [...new Set(effective)]
}
