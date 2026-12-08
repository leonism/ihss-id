import { describe, expect, it } from 'vitest'
import fs from 'node:fs'
import { assertBootstrapTarget, existingProfileMatches, EXPECTED_PROJECT_REF } from '../scripts/bootstrap-super-admin-guards.mjs'

describe('bootstrap project target guard', () => {
  it('pins hosted production project ref without environment override', () => {
    expect(EXPECTED_PROJECT_REF).toBe('uitozuuuvypkqdnslsij')
    expect(assertBootstrapTarget('https://uitozuuuvypkqdnslsij.supabase.co').isHostedSupabase).toBe(true)
    expect(() => assertBootstrapTarget('https://other-project.supabase.co')).toThrow(/pinned project ref/)
  })

  it('allows local Supabase only on loopback hosts', () => {
    expect(assertBootstrapTarget('http://127.0.0.1:54321').projectRef).toBe('local')
    expect(assertBootstrapTarget('http://localhost:54321').projectRef).toBe('local')
    expect(() => assertBootstrapTarget('https://example.com')).toThrow(/pinned Supabase project/)
  })
})

describe('existing bootstrap profile validation', () => {
  const expected = {
    auth_user_id: 'auth-user-id',
    email: 'root@example.org',
    username: 'root',
    full_name: 'IHSS Root',
  }

  it('accepts an exact existing super-admin profile without resetting first-login state', () => {
    expect(existingProfileMatches({
      ...expected,
      is_active: true,
      is_super_admin: true,
      is_first_login: false,
      role_name: 'PLATFORM_ADMIN',
    }, expected)).toBe(true)
  })

  it('rejects an identity mismatch rather than overwriting an existing user', () => {
    expect(existingProfileMatches({
      ...expected,
      username: 'different',
      is_active: true,
      is_super_admin: true,
      role_name: 'PLATFORM_ADMIN',
    }, expected)).toBe(false)
  })
})

describe('bootstrap script safeguards', () => {
  const source = fs.readFileSync('scripts/bootstrap-super-admin.mjs', 'utf8')

  it('does not allow an environment override for the pinned project ref', () => {
    expect(source).not.toContain('BOOTSTRAP_EXPECTED_PROJECT_REF')
    expect(source).toContain('assertBootstrapTarget(url)')
  })

  it('checks existing super-admins before creating an Auth user', () => {
    expect(source.indexOf('otherSuperAdmin && !allowSecond')).toBeLessThan(source.indexOf('createUser({'))
  })

  it('rolls back a newly created Auth user if its profile insert fails', () => {
    expect(source).toContain('admin.auth.admin.deleteUser(createdAuthUserId)')
  })

  it('never overwrites an existing application profile', () => {
    expect(source).toContain('already_configured')
    expect(source).toContain('no fields were changed')
  })
})
