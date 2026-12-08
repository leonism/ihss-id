import { describe, expect, it } from 'vitest'
import { isSuperAdminOnlyPermission, permissionsForRole } from '../server/utils/permissions'

describe('permissionsForRole', () => {
  it('gives Facility Admin own-scope permissions only', () => {
    const perms = permissionsForRole('FACILITY_ADMIN')
    expect(perms).toContain('ticket.create')
    expect(perms).not.toContain('user.role.assign')
    expect(perms).not.toContain('audit.read')
    expect(perms).not.toContain('report.export')
  })

  it('gives Kemenkes read-only scoped audit access, never export', () => {
    const perms = permissionsForRole('KEMENKES')
    expect(perms).toContain('audit.read')
    expect(perms).not.toContain('audit.export')
    expect(perms).not.toContain('user.create')
  })

  it('does not give an ordinary Platform Admin audit or super-admin-only permissions', () => {
    const perms = permissionsForRole('PLATFORM_ADMIN', false)
    expect(perms).not.toContain('audit.read')
    expect(perms).not.toContain('audit.export')
    expect(perms).not.toContain('user.role.assign')
    expect(perms).not.toContain('config.manage')
  })

  it('gives super-admin the full audit and protected administration permissions', () => {
    const perms = permissionsForRole('PLATFORM_ADMIN', true)
    expect(perms).toContain('audit.read')
    expect(perms).toContain('audit.export')
    expect(perms).toContain('user.role.assign')
    expect(perms).toContain('config.manage')
  })

  it('identifies only export and protected administration as super-admin-only', () => {
    expect(isSuperAdminOnlyPermission('audit.export')).toBe(true)
    expect(isSuperAdminOnlyPermission('audit.read')).toBe(false)
    expect(isSuperAdminOnlyPermission('user.role.assign')).toBe(true)
    expect(isSuperAdminOnlyPermission('config.manage')).toBe(true)
  })
})
