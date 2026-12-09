import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  createSupabaseServerClient: vi.fn(),
  ok: vi.fn((_event: unknown, data: unknown) => ({ success: true, data })),
  fail: vi.fn((_event: unknown, status: number, code: string, message: string, details?: unknown) => {
    throw Object.assign(new Error(message), {
      statusCode: status,
      data: { error: { code, message, details } },
    })
  }),
  setHeader: vi.fn(),
  getHeader: vi.fn(),
}))

vi.mock('../server/utils/supabase', () => ({
  createSupabaseServerClient: mocks.createSupabaseServerClient,
}))
vi.mock('../server/utils/auth-contract', () => ({
  ok: mocks.ok,
  fail: mocks.fail,
}))

import {
  assignUserRole,
  parseIfMatch,
  parseLifecycleReason,
  parseRoleMutation,
  parseScopeMutation,
  UserAdminValidationError,
  updateUserScope,
  setUserActiveState,
} from '../server/utils/user-admin'

const USER_ID = 'a1000000-0000-0000-0000-000000000001'
const FACILITY_ID = '20000000-0000-0000-0000-000000000001'
const REGION_ID = '10000000-0000-0000-0000-000000000001'
const UPDATED_AT = '2026-12-09T03:04:05.123456+00:00'

function event() {
  return { context: {}, node: { req: { headers: {} } } } as any
}

beforeEach(() => {
  vi.clearAllMocks()
  vi.stubGlobal('getHeader', mocks.getHeader)
  vi.stubGlobal('setHeader', mocks.setHeader)
  mocks.getHeader.mockReturnValue(`"${UPDATED_AT}"`)
  mocks.createSupabaseServerClient.mockReturnValue({
    rpc: vi.fn().mockResolvedValue({
      data: {
        id: USER_ID,
        updated_at: UPDATED_AT,
        is_active: true,
      },
      error: null,
    }),
  })
})

afterEach(() => vi.unstubAllGlobals())

describe('user-admin payload parsers', () => {
  it('accepts the supported role assignment contract and normalizes the reason', () => {
    expect(parseRoleMutation({
      role_name: 'KEMENKES',
      reason: ' Approved national access ',
    })).toEqual({
      role_name: 'KEMENKES',
      reason: 'Approved national access',
    })
  })

  it('rejects role assignment fields outside the strict allowlist', () => {
    expect(() => parseRoleMutation({
      role_name: 'KEMENKES',
      reason: 'Approved national access',
      is_super_admin: true,
    })).toThrowError(UserAdminValidationError)
  })

  it('requires an adequately detailed reason', () => {
    expect(() => parseLifecycleReason({ reason: 'short' }))
      .toThrowError(UserAdminValidationError)
    expect(parseLifecycleReason({ reason: ' Access restored after review ' }))
      .toBe('Access restored after review')
  })

  it('accepts a complete facility-admin scope replacement', () => {
    expect(parseScopeMutation({
      facility_id: FACILITY_ID,
      region_id: null,
      jurisdictions: [],
      assignment_facility_ids: [],
      reason: 'Facility responsibility changed',
    })).toMatchObject({
      facility_id: FACILITY_ID,
      region_id: null,
      jurisdictions: [],
      assignment_facility_ids: [],
    })
  })

  it('accepts province and city jurisdiction scopes with canonical identifiers', () => {
    expect(parseScopeMutation({
      facility_id: null,
      region_id: null,
      jurisdictions: [
        { level: 'PROVINCE', province_code: '32', region_id: null },
        { level: 'CITY', province_code: '32', region_id: REGION_ID },
      ],
      assignment_facility_ids: [],
      reason: 'Regional responsibility changed',
    }).jurisdictions).toEqual([
      { level: 'PROVINCE', province_code: '32', region_id: null },
      { level: 'CITY', province_code: '32', region_id: REGION_ID },
    ])
  })

  it('rejects duplicate, extra or malformed scope fields before an RPC call', () => {
    const base = {
      facility_id: null,
      region_id: null,
      jurisdictions: [],
      assignment_facility_ids: [FACILITY_ID, FACILITY_ID],
      reason: 'Engineer facility assignment changed',
    }
    expect(() => parseScopeMutation(base)).toThrowError(UserAdminValidationError)
    expect(() => parseScopeMutation({
      ...base,
      assignment_facility_ids: [],
      super_admin: true,
    })).toThrowError(UserAdminValidationError)
    expect(() => parseScopeMutation({
      ...base,
      assignment_facility_ids: [],
      jurisdictions: [{ level: 'CITY', province_code: '32', region_id: null }],
    })).toThrowError(UserAdminValidationError)
  })
})

describe('user-admin optimistic concurrency and RPC calls', () => {
  it('preserves the exact microsecond timestamp from If-Match', () => {
    expect(parseIfMatch(event())).toBe(UPDATED_AT)
  })

  it('rejects missing, weak or malformed If-Match values', () => {
    mocks.getHeader.mockReturnValue('W/"2026-12-09T03:04:05.123Z"')
    expect(() => parseIfMatch(event())).toThrow()
    mocks.getHeader.mockReturnValue(undefined)
    expect(() => parseIfMatch(event())).toThrow()
  })

  it('calls the role RPC with the caller identity and exact ETag timestamp', async () => {
    const supabase = { rpc: vi.fn().mockResolvedValue({
      data: { id: USER_ID, updated_at: UPDATED_AT },
      error: null,
    }) }
    mocks.createSupabaseServerClient.mockReturnValue(supabase)

    await assignUserRole(event(), USER_ID, {
      role_name: 'PLATFORM_ADMIN',
      reason: 'Approved access change',
    })

    expect(supabase.rpc).toHaveBeenCalledWith('assign_user_role', {
      p_target_user_id: USER_ID,
      p_role_name: 'PLATFORM_ADMIN',
      p_reason: 'Approved access change',
      p_expected_updated_at: UPDATED_AT,
    })
    expect(mocks.setHeader).toHaveBeenCalledWith(event(), 'ETag', `"${UPDATED_AT}"`)
  })

  it('sends an atomic role plus scope replacement to the scope RPC', async () => {
    const supabase = { rpc: vi.fn().mockResolvedValue({
      data: { id: USER_ID, updated_at: UPDATED_AT },
      error: null,
    }) }
    mocks.createSupabaseServerClient.mockReturnValue(supabase)

    await updateUserScope(event(), USER_ID, {
      role_name: 'FIELD_ENGINEER',
      facility_id: null,
      region_id: null,
      jurisdictions: [],
      assignment_facility_ids: [FACILITY_ID],
      reason: 'Engineer assignment updated',
    })

    expect(supabase.rpc).toHaveBeenCalledWith('update_user_scope', {
      p_target_user_id: USER_ID,
      p_role_name: 'FIELD_ENGINEER',
      p_facility_id: null,
      p_region_id: null,
      p_jurisdictions: [],
      p_assignment_facility_ids: [FACILITY_ID],
      p_reason: 'Engineer assignment updated',
      p_expected_updated_at: UPDATED_AT,
    })
  })

  it('sends deactivation and reactivation through the same guarded lifecycle RPC', async () => {
    const supabase = { rpc: vi.fn().mockResolvedValue({
      data: { id: USER_ID, updated_at: UPDATED_AT },
      error: null,
    }) }
    mocks.createSupabaseServerClient.mockReturnValue(supabase)

    await setUserActiveState(event(), USER_ID, false, 'Access removed after review')
    await setUserActiveState(event(), USER_ID, true, 'Access restored after review')

    expect(supabase.rpc).toHaveBeenNthCalledWith(1, 'set_user_active_state', {
      p_target_user_id: USER_ID,
      p_is_active: false,
      p_reason: 'Access removed after review',
      p_expected_updated_at: UPDATED_AT,
    })
    expect(supabase.rpc).toHaveBeenNthCalledWith(2, 'set_user_active_state', {
      p_target_user_id: USER_ID,
      p_is_active: true,
      p_reason: 'Access restored after review',
      p_expected_updated_at: UPDATED_AT,
    })
  })

  it('maps a stale database version to 409 conflict', async () => {
    const supabase = { rpc: vi.fn().mockResolvedValue({
      data: null,
      error: { code: '40001', message: 'USER_VERSION_CONFLICT' },
    }) }
    mocks.createSupabaseServerClient.mockReturnValue(supabase)

    await expect(assignUserRole(event(), USER_ID, {
      role_name: 'KEMENKES',
      reason: 'Approved access change',
    })).rejects.toMatchObject({
      statusCode: 409,
      data: { error: { code: 'CONFLICT' } },
    })
  })

  it('maps the last active super-admin guard to a business-rule violation', async () => {
    const supabase = { rpc: vi.fn().mockResolvedValue({
      data: null,
      error: { code: '42501', message: 'LAST_SUPER_ADMIN_REQUIRED' },
    }) }
    mocks.createSupabaseServerClient.mockReturnValue(supabase)

    await expect(setUserActiveState(event(), USER_ID, false, 'Access removed after review'))
      .rejects.toMatchObject({
        statusCode: 422,
        data: { error: { code: 'BUSINESS_RULE_VIOLATION' } },
      })
  })
})
