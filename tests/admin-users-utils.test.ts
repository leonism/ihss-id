import { describe, expect, it } from 'vitest'
import {
  ADMIN_STATE_MESSAGES,
  buildUserListQuery,
  createIdempotencyTracker,
  directoryEmptyState,
  formatDateTime,
  hasActiveDirectoryFilters,
  mapAdminError,
  requiresAtomicRoleAndScope,
  ROLE_LABELS,
  ROLE_OPTIONS,
  scopeShapeForRole,
  USER_ROLE_NAMES,
  validateAdministrativeReason,
  validateInviteForm,
  validateProfileUpdate,
} from '../app/utils/admin-users'

const validInvite = {
  username: 'field.engineer',
  full_name: 'Field Engineer',
  email: 'engineer@example.test',
  phone: '',
  role_name: 'FIELD_ENGINEER',
  facility_id: '',
  assignment_facility_ids: [] as string[],
  jurisdictions: [] as { level: 'PROVINCE' | 'CITY'; province_code: string; region_id: string | null }[],
}

describe('role scope rules', () => {
  it('maps the five canonical roles to their scope shape', () => {
    expect(USER_ROLE_NAMES).toHaveLength(5)
    expect(scopeShapeForRole('FACILITY_ADMIN')).toBe('FACILITY')
    expect(scopeShapeForRole('FIELD_ENGINEER')).toBe('ASSIGNMENTS')
    expect(scopeShapeForRole('DINAS_KESEHATAN')).toBe('JURISDICTIONS')
    expect(scopeShapeForRole('PLATFORM_ADMIN')).toBe('NATIONAL')
    expect(scopeShapeForRole('KEMENKES')).toBe('NATIONAL')
    expect(ROLE_OPTIONS.map(option => option.value)).toEqual([...USER_ROLE_NAMES])
    for (const role of USER_ROLE_NAMES) {
      expect(ROLE_LABELS[role].id.length).toBeGreaterThan(0)
      expect(ROLE_LABELS[role].en.length).toBeGreaterThan(0)
    }
  })

  it('flags transitions that need one atomic role-and-scope update', () => {
    expect(requiresAtomicRoleAndScope('FACILITY_ADMIN', 'KEMENKES')).toBe(true)
    expect(requiresAtomicRoleAndScope('PLATFORM_ADMIN', 'KEMENKES')).toBe(false)
    expect(requiresAtomicRoleAndScope('FACILITY_ADMIN', 'FACILITY_ADMIN')).toBe(false)
  })
})

describe('directory query building', () => {
  const base = {
    q: '',
    role: '',
    facilityId: '',
    regionId: '',
    isActive: '' as const,
    sort: '-created_at',
    page: 1,
    pageSize: 25,
  }

  it('omits empty filters and keeps supported values', () => {
    expect(buildUserListQuery(base)).toEqual({ page: 1, page_size: 25, sort: '-created_at' })
    expect(buildUserListQuery({
      ...base,
      q: '  siti ',
      role: 'DINAS_KESEHATAN',
      facilityId: 'f1',
      regionId: 'r1',
      isActive: 'false',
      sort: 'full_name',
      page: 3,
      pageSize: 50,
    })).toEqual({
      q: 'siti',
      role: 'DINAS_KESEHATAN',
      facility_id: 'f1',
      region_id: 'r1',
      is_active: 'false',
      sort: 'full_name',
      page: 3,
      page_size: 50,
    })
  })

  it('clamps pagination to the API contract and falls back on unknown sort', () => {
    expect(buildUserListQuery({ ...base, page: 0, pageSize: 500, sort: 'name; drop table' })).toEqual({
      page: 1,
      page_size: 100,
      sort: '-created_at',
    })
    expect(buildUserListQuery({ ...base, page: Number.NaN, pageSize: 0 })).toEqual({
      page: 1,
      page_size: 25,
      sort: '-created_at',
    })
  })

  it('distinguishes no data from no results and detects active filters', () => {
    expect(directoryEmptyState(false, 0, false)).toBe('none')
    expect(directoryEmptyState(true, 0, false)).toBe('no-data')
    expect(directoryEmptyState(true, 0, true)).toBe('no-results')
    expect(directoryEmptyState(true, 2, true)).toBe('none')
    expect(hasActiveDirectoryFilters(base)).toBe(false)
    expect(hasActiveDirectoryFilters({ ...base, isActive: 'true' })).toBe(true)
    expect(hasActiveDirectoryFilters({ ...base, q: '   ' })).toBe(false)
  })
})

describe('invitation validation', () => {
  it('accepts every canonical role with its required scope', () => {
    const withJurisdiction = validateInviteForm({
      ...validInvite,
      role_name: 'DINAS_KESEHATAN',
      jurisdictions: [{ level: 'PROVINCE', province_code: '32', region_id: null }],
    }, { isSuperAdmin: false })
    expect(withJurisdiction.errors).toEqual({})
    expect(withJurisdiction.payload?.jurisdictions).toHaveLength(1)

    const facility = validateInviteForm({
      ...validInvite,
      role_name: 'FACILITY_ADMIN',
      facility_id: '11111111-1111-4111-8111-111111111111',
    }, { isSuperAdmin: false })
    expect(facility.payload?.facility_id).toBe('11111111-1111-4111-8111-111111111111')
    expect(facility.payload?.jurisdictions).toEqual([])

    const engineer = validateInviteForm({
      ...validInvite,
      assignment_facility_ids: ['11111111-1111-4111-8111-111111111111'],
    }, { isSuperAdmin: false })
    expect(engineer.payload?.assignment_facility_ids).toHaveLength(1)

    for (const role_name of ['KEMENKES', 'PLATFORM_ADMIN'] as const) {
      const national = validateInviteForm({ ...validInvite, role_name }, { isSuperAdmin: true })
      expect(national.errors).toEqual({})
      expect(national.payload).toMatchObject({
        role_name,
        facility_id: null,
        region_id: null,
        jurisdictions: [],
        assignment_facility_ids: [],
      })
    }
  })

  it('rejects role-specific scope violations and normalises user input', () => {
    expect(validateInviteForm({ ...validInvite, role_name: 'FACILITY_ADMIN' }, { isSuperAdmin: false }).errors.facility_id)
      .toContain('Pilih fasilitas')
    expect(validateInviteForm({ ...validInvite, role_name: 'DINAS_KESEHATAN' }, { isSuperAdmin: false }).errors.jurisdictions)
      .toContain('setidaknya satu wilayah')

    const normalised = validateInviteForm({
      ...validInvite,
      username: '  New.Person ',
      email: ' NEW.PERSON@Example.TEST ',
      phone: '+62 812-3456-7890',
    }, { isSuperAdmin: false })
    expect(normalised.errors).toEqual({})
    expect(normalised.payload).toMatchObject({
      username: 'NEW.PERSON',
      email: 'new.person@example.test',
      phone: '+62 812-3456-7890',
    })
  })

  it('never grants Platform Admin scope to a non-super-admin', () => {
    const result = validateInviteForm({ ...validInvite, role_name: 'PLATFORM_ADMIN' }, { isSuperAdmin: false })
    expect(result.payload).toBeNull()
    expect(result.errors.role_name).toContain('super-admin')
  })

  it('reports field-specific validation errors together', () => {
    const result = validateInviteForm({
      username: 'x',
      full_name: ' ',
      email: 'not-an-email',
      phone: 'abc',
      role_name: '',
      facility_id: '',
      assignment_facility_ids: [],
      jurisdictions: [],
    }, { isSuperAdmin: false })
    expect(Object.keys(result.errors).sort()).toEqual(['email', 'full_name', 'phone', 'role_name', 'username'])
    expect(result.payload).toBeNull()
  })

  it('validates profile edits and administrative reasons against the API contract', () => {
    expect(validateProfileUpdate({ full_name: 'Nama', phone: '' })).toEqual({})
    expect(validateProfileUpdate({ full_name: '', phone: 'abc' })).toHaveProperty('full_name')
    expect(validateProfileUpdate({ full_name: 'Nama', phone: 'abc' })).toHaveProperty('phone')

    expect(validateAdministrativeReason('       ')).not.toBeNull()
    expect(validateAdministrativeReason('1234567')).not.toBeNull()
    expect(validateAdministrativeReason('  12345678  ')).toBeNull()
    expect(validateAdministrativeReason('x'.repeat(500))).toBeNull()
    expect(validateAdministrativeReason('x'.repeat(501))).not.toBeNull()
  })
})

describe('idempotency key handling', () => {
  it('reuses the key for the same logical request and rotates on change', () => {
    let counter = 0
    const tracker = createIdempotencyTracker(() => `key-${++counter}`)
    const payload = { username: 'a', email: 'a@example.test' }
    expect(tracker.keyFor(payload)).toBe('key-1')
    expect(tracker.keyFor(payload)).toBe('key-1')
    expect(tracker.keyFor({ ...payload, email: 'b@example.test' })).toBe('key-2')
    expect(tracker.current).toBe('key-2')
    tracker.reset()
    expect(tracker.current).toBeNull()
    expect(tracker.keyFor(payload)).toBe('key-3')
  })
})

describe('admin error mapping', () => {
  it('maps permission, concurrency and provisioning outcomes', () => {
    expect(mapAdminError({ statusCode: 403 })).toMatchObject({ kind: 'FORBIDDEN', status: 403 })
    expect(mapAdminError({ status: 409, data: { error: { code: 'IN_PROGRESS' } } })).toMatchObject({ kind: 'IN_PROGRESS' })
    expect(mapAdminError({ status: 409, data: { error: { code: 'RECONCILIATION_REQUIRED' } } })).toMatchObject({ kind: 'RECONCILIATION_REQUIRED' })
    expect(mapAdminError({ status: 409, data: { error: { code: 'DUPLICATE_RECORD' } } })).toMatchObject({ kind: 'DUPLICATE' })
    expect(mapAdminError({ status: 409, data: { error: { code: 'CONFLICT' } } })).toMatchObject({ kind: 'CONFLICT' })
    expect(mapAdminError({ status: 422 })).toMatchObject({ kind: 'VALIDATION' })
    expect(mapAdminError({ status: 503 })).toMatchObject({ kind: 'UNAVAILABLE' })
  })

  it('treats a request that never reached the server as offline and keeps request ids', () => {
    expect(mapAdminError(new Error('network'))).toMatchObject({ kind: 'OFFLINE', status: null })
    expect(mapAdminError({
      statusCode: 400,
      data: { error: { code: 'VALIDATION_ERROR' }, meta: { request_id: 'req-1' } },
    })).toMatchObject({ kind: 'VALIDATION', requestId: 'req-1' })
  })

  it('reads Retry-After from the response headers', () => {
    const state = mapAdminError({
      statusCode: 409,
      data: { error: { code: 'IN_PROGRESS' } },
      response: { headers: { get: (name: string) => name === 'retry-after' ? '7' : null } },
    })
    expect(state.retryAfterSeconds).toBe(7)
  })
})

describe('bilingual state catalogue', () => {
  it('provides Indonesian and English copy for the ten mandatory states', () => {
    const required = [
      'loading', 'refreshing', 'emptyNoData', 'emptyNoResults', 'error',
      'forbidden', 'offline', 'stale', 'queued', 'conflict',
    ] as const
    for (const key of required) {
      expect(ADMIN_STATE_MESSAGES[key].id.length).toBeGreaterThan(0)
      expect(ADMIN_STATE_MESSAGES[key].en.length).toBeGreaterThan(0)
      expect(ADMIN_STATE_MESSAGES[key].id).not.toBe(ADMIN_STATE_MESSAGES[key].en)
    }
    expect(ADMIN_STATE_MESSAGES.referenceUnavailable.id).toContain('referensi')
  })

  it('formats timestamps per locale and hides invalid values', () => {
    expect(formatDateTime(null, 'id')).toBe('—')
    expect(formatDateTime('not-a-date', 'en')).toBe('—')
    expect(formatDateTime('2026-12-09T10:15:00.000Z', 'en').length).toBeGreaterThan(4)
  })
})
