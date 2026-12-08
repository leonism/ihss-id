import { describe, expect, it } from 'vitest'
import { permissionsForRole } from '../server/utils/permissions'

describe('permissionsForRole', () => {
  it('gives facility admin own-scope permissions only', () => {
    const perms = permissionsForRole('FACILITY_ADMIN')
    expect(perms).toContain('ticket.create')
    expect(perms).not.toContain('user.role.assign')
    expect(perms).not.toContain('report.export')
  })

  it('does not make kemenkes a super-admin or full audit reader', () => {
    const perms = permissionsForRole('KEMENKES')
    expect(perms).not.toContain('audit.read')
    expect(perms).not.toContain('user.create')
  })

  it('gives audit.read only to super-admin platform admin', () => {
    expect(permissionsForRole('PLATFORM_ADMIN', false)).not.toContain('audit.read')
    expect(permissionsForRole('PLATFORM_ADMIN', true)).toContain('audit.read')
  })
})
