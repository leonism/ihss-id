import { describe, expect, it } from 'vitest'
import {
  parseUserProvisioningPayload,
  UserProvisioningValidationError,
} from '../server/utils/user-provisioning'

const facilityId = '20000000-0000-0000-0000-000000000001'
const regionId = '10000000-0000-0000-0000-000000000001'

function valid(overrides: Record<string, unknown> = {}) {
  return {
    username: '  uat-fa-010 ',
    full_name: ' UAT Facility Admin 10 ',
    email: ' UAT-FA-010@IHSS.TEST ',
    phone: ' +622100000010 ',
    role_name: 'FACILITY_ADMIN',
    facility_id: facilityId,
    jurisdictions: [],
    assignment_facility_ids: [],
    ...overrides,
  }
}

describe('parseUserProvisioningPayload', () => {
  it('normalizes identity fields and facility scope', () => {
    expect(parseUserProvisioningPayload(valid())).toEqual({
      username: 'UAT-FA-010',
      full_name: 'UAT Facility Admin 10',
      email: 'uat-fa-010@ihss.test',
      phone: '+622100000010',
      role_name: 'FACILITY_ADMIN',
      facility_id: facilityId,
      region_id: null,
      jurisdictions: [],
      assignment_facility_ids: [],
    })
  })

  it('accepts a field engineer without assignments but leaves warning creation to the service response', () => {
    const parsed = parseUserProvisioningPayload(valid({
      role_name: 'FIELD_ENGINEER',
      facility_id: null,
      assignment_facility_ids: [],
    }))
    expect(parsed.role_name).toBe('FIELD_ENGINEER')
    expect(parsed.assignment_facility_ids).toEqual([])
  })

  it('accepts field engineer multi-facility assignments', () => {
    const parsed = parseUserProvisioningPayload(valid({
      role_name: 'FIELD_ENGINEER',
      facility_id: null,
      assignment_facility_ids: [facilityId, '20000000-0000-0000-0000-000000000002'],
    }))
    expect(parsed.assignment_facility_ids).toHaveLength(2)
  })

  it('accepts province and city jurisdiction objects for Dinas Kesehatan', () => {
    const parsed = parseUserProvisioningPayload(valid({
      role_name: 'DINAS_KESEHATAN',
      facility_id: null,
      jurisdictions: [
        { level: 'PROVINCE', province_code: '32', region_id: null },
        { level: 'CITY', province_code: '32', region_id: regionId },
      ],
    }))
    expect(parsed.jurisdictions).toEqual([
      { level: 'PROVINCE', province_code: '32', region_id: null },
      { level: 'CITY', province_code: '32', region_id: regionId },
    ])
  })

  it('allows national roles only without operational scope assignments', () => {
    const parsed = parseUserProvisioningPayload(valid({
      role_name: 'KEMENKES',
      facility_id: null,
    }))
    expect(parsed.role_name).toBe('KEMENKES')
    expect(parsed.facility_id).toBeNull()
  })

  it('accepts Platform Admin target payload for the route-level super-admin gate', () => {
    expect(parseUserProvisioningPayload(valid({
      role_name: 'PLATFORM_ADMIN',
      facility_id: null,
    })).role_name).toBe('PLATFORM_ADMIN')
  })

  it('rejects unknown or privileged fields', () => {
    for (const field of ['role_id', 'auth_user_id', 'is_active', 'is_super_admin', 'password', 'created_by']) {
      expect(() => parseUserProvisioningPayload(valid({ [field]: 'forbidden' })))
        .toThrow(UserProvisioningValidationError)
    }
  })

  it('rejects malformed username, email, name and phone', () => {
    expect(() => parseUserProvisioningPayload(valid({ username: 'a' }))).toThrow(UserProvisioningValidationError)
    expect(() => parseUserProvisioningPayload(valid({ email: 'not-an-email' }))).toThrow(UserProvisioningValidationError)
    expect(() => parseUserProvisioningPayload(valid({ full_name: ' ' }))).toThrow(UserProvisioningValidationError)
    expect(() => parseUserProvisioningPayload(valid({ phone: 'abc' }))).toThrow(UserProvisioningValidationError)
  })

  it('rejects invalid role-specific scopes', () => {
    expect(() => parseUserProvisioningPayload(valid({
      role_name: 'FIELD_ENGINEER',
      facility_id: facilityId,
    }))).toThrow(UserProvisioningValidationError)
    expect(() => parseUserProvisioningPayload(valid({
      role_name: 'DINAS_KESEHATAN',
      facility_id: null,
      jurisdictions: [],
    }))).toThrow(UserProvisioningValidationError)
    expect(() => parseUserProvisioningPayload(valid({
      role_name: 'KEMENKES',
      facility_id: facilityId,
    }))).toThrow(UserProvisioningValidationError)
  })

  it('rejects malformed or duplicate jurisdiction entries', () => {
    expect(() => parseUserProvisioningPayload(valid({
      role_name: 'DINAS_KESEHATAN',
      facility_id: null,
      jurisdictions: [{ level: 'CITY', province_code: '32', region_id: null }],
    }))).toThrow(UserProvisioningValidationError)

    expect(() => parseUserProvisioningPayload(valid({
      role_name: 'DINAS_KESEHATAN',
      facility_id: null,
      jurisdictions: [
        { level: 'PROVINCE', province_code: '32', region_id: null },
        { level: 'PROVINCE', province_code: '32', region_id: null },
      ],
    }))).toThrow(UserProvisioningValidationError)
  })

  it('rejects duplicate and invalid facility assignment IDs', () => {
    expect(() => parseUserProvisioningPayload(valid({
      role_name: 'FIELD_ENGINEER',
      facility_id: null,
      assignment_facility_ids: [facilityId, facilityId],
    }))).toThrow(UserProvisioningValidationError)
    expect(() => parseUserProvisioningPayload(valid({
      role_name: 'FIELD_ENGINEER',
      facility_id: null,
      assignment_facility_ids: ['not-a-uuid'],
    }))).toThrow(UserProvisioningValidationError)
  })
})
