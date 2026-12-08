import { describe, expect, it } from 'vitest'
import { isSuperAdminOnlyPermission, permissionsForRole } from '../server/utils/permissions'

describe('permissionsForRole', () => {
  it('gives facility admin own-scope permissions only', () => {
    const perms = permissionsForRole('FACILITY_ADMIN')
    expect(perms).toContain('ticket.create')
    expect(perms).not.toContain('user.role.assign')
    expect(perms).not.toContain('report.export')
  })

  it('does not make Kemenkes a super-admin', () => {
    const perms = permissionsForRole('KEMENKES')
    expect(perms).toContain('audit.read')
    expect(perms).not.toContain('user.create')
    expect(perms).not.toContain('config.manage')
  })

  it('keeps privileged role and configuration permissions away from ordinary Platform Admins', () => {
    const perms = permissionsForRole('PLATFORM_ADMIN', false)
    expect(perms).not.toContain('user.role.assign')
    expect(perms).not.toContain('config.manage')
    expect(isSuperAdminOnlyPermission('user.role.assign')).toBe(true)
    expect(isSuperAdminOnlyPermission('config.manage')).toBe(true)
  })

  it('grants the reserved permissions only to a super-admin identity', () => {
    const perms = permissionsForRole('PLATFORM_ADMIN', true)
    expect(perms).toContain('user.role.assign')
    expect(perms).toContain('config.manage')
  })
})
