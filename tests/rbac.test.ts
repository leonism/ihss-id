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

  it('gives audit.read and audit.export only to super-admin platform admin', () => {
    const ordinaryAdmin = permissionsForRole('PLATFORM_ADMIN', false)
    const superAdmin = permissionsForRole('PLATFORM_ADMIN', true)

    expect(ordinaryAdmin).not.toContain('audit.read')
    expect(ordinaryAdmin).not.toContain('audit.export')
    expect(superAdmin).toContain('audit.read')
    expect(superAdmin).toContain('audit.export')
  })

  it('does not grant audit export to Kemenkes or Dinas', () => {
    expect(permissionsForRole('KEMENKES')).not.toContain('audit.export')
    expect(permissionsForRole('DINAS_KESEHATAN')).not.toContain('audit.export')
  })
})
