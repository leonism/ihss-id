import { permissionsForRole } from './permissions'

export function dashboardSectionsForRole(roleName: string, isSuperAdmin = false): string[] {
  const permissions = new Set(permissionsForRole(roleName, isSuperAdmin))
  const sections: string[] = []
  if (permissions.has('equipment.read')) sections.push('equipment')
  if (permissions.has('pm.read')) sections.push('maintenance')
  if (permissions.has('ticket.read')) sections.push('tickets')
  if (permissions.has('distribution.read')) sections.push('distributions')
  if (permissions.has('reference.read')) sections.push('facilities')
  if (permissions.has('notification.read')) sections.push('notifications')
  return sections
}
