import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import {
  parseEditableUserProfile,
  ProfileUpdateValidationError,
  profileEtag,
  updateUserProfile,
} from '../server/utils/profile-update'

const mocks = vi.hoisted(() => ({
  createSupabaseServerClient: vi.fn(),
  getHeader: vi.fn(),
  setHeader: vi.fn(),
}))

vi.mock('../server/utils/supabase', () => ({
  createSupabaseServerClient: mocks.createSupabaseServerClient,
}))

vi.mock('../server/utils/auth-contract', () => ({
  ok: (_event: any, data: any) => ({ success: true, data }),
  fail: (_event: any, statusCode: number, code: string, message: string, details?: unknown) => {
    const error: any = new Error(message)
    error.statusCode = statusCode
    error.data = { error: { code, message, ...(details === undefined ? {} : { details }) } }
    throw error
  },
}))

function makeQuery(result: any) {
  const query: any = {}
  for (const method of ['select', 'eq', 'update']) {
    query[method] = vi.fn(() => query)
  }
  query.maybeSingle = vi.fn().mockResolvedValue(result)
  return query
}

const current = { id: 'a1000000-0000-0000-0000-000000000001', updated_at: '2026-12-09T00:00:00+00:00' }
const updated = {
  id: current.id,
  username: 'UAT-FA-001',
  full_name: 'Updated Name',
  email: 'uat-fa-001@ihss.test',
  phone: '+622100000001',
  role_id: 'role-id',
  facility_id: 'facility-id',
  region_id: null,
  is_active: true,
  is_first_login: false,
  is_super_admin: false,
  last_login_at: null,
  created_at: '2026-12-01T00:00:00+00:00',
  updated_at: '2026-12-09T00:01:00+00:00',
  roles: { role_name: 'FACILITY_ADMIN', display_name: 'Facility Admin' },
}

describe('parseEditableUserProfile', () => {
  it('trims the full name and normalizes an empty optional phone to null', () => {
    expect(parseEditableUserProfile({ full_name: '  Gerry Test  ', phone: '  ' })).toEqual({
      full_name: 'Gerry Test',
      phone: null,
    })
  })

  it('allows clearing phone explicitly', () => {
    expect(parseEditableUserProfile({ phone: null })).toEqual({ phone: null })
  })

  it('rejects email, role, scope, status and unknown fields', () => {
    for (const field of ['email', 'role_id', 'facility_id', 'region_id', 'is_active', 'is_super_admin', 'auth_user_id']) {
      expect(() => parseEditableUserProfile({ [field]: 'forbidden' })).toThrow(ProfileUpdateValidationError)
    }
  })

  it('rejects empty names, malformed phone numbers and empty updates', () => {
    expect(() => parseEditableUserProfile({ full_name: '  ' })).toThrow(ProfileUpdateValidationError)
    expect(() => parseEditableUserProfile({ phone: 'abc' })).toThrow(ProfileUpdateValidationError)
    expect(() => parseEditableUserProfile({})).toThrow(ProfileUpdateValidationError)
  })
})

describe('profileEtag', () => {
  it('preserves the full timestamp for strong If-Match comparison', () => {
    expect(profileEtag(current.updated_at)).toBe('"2026-12-09T00:00:00+00:00"')
  })
})

describe('updateUserProfile', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.getHeader.mockReturnValue(profileEtag(current.updated_at))
    mocks.setHeader.mockImplementation(() => undefined)
    vi.stubGlobal('setHeader', mocks.setHeader)
  })

  afterEach(() => vi.unstubAllGlobals())

  it('uses the caller-scoped client and exact updated_at compare-and-swap', async () => {
    const currentQuery = makeQuery({ data: current, error: null })
    const updateQuery = makeQuery({ data: updated, error: null })
    const from = vi.fn()
      .mockReturnValueOnce(currentQuery)
      .mockReturnValueOnce(updateQuery)
    mocks.createSupabaseServerClient.mockReturnValue({ from })
    vi.stubGlobal('getHeader', mocks.getHeader)
    vi.stubGlobal('setHeader', mocks.setHeader)

    const result = await updateUserProfile(
      { context: {} } as any,
      { id: current.id } as any,
      current.id,
      { full_name: 'Updated Name', phone: '+622100000001' },
    )

    expect(from).toHaveBeenNthCalledWith(1, 'users')
    expect(from).toHaveBeenNthCalledWith(2, 'users')
    expect(updateQuery.update).toHaveBeenCalledWith({
      full_name: 'Updated Name',
      phone: '+622100000001',
    })
    expect(updateQuery.eq).toHaveBeenNthCalledWith(1, 'id', current.id)
    expect(updateQuery.eq).toHaveBeenNthCalledWith(2, 'updated_at', current.updated_at)
    expect(mocks.setHeader).toHaveBeenCalledWith(expect.anything(), 'ETag', profileEtag(updated.updated_at))
    expect(result.data).toMatchObject({
      id: current.id,
      full_name: 'Updated Name',
      role: { name: 'FACILITY_ADMIN' },
    })
    expect(result.data).not.toHaveProperty('auth_user_id')
    expect(result.data).not.toHaveProperty('password')
  })

  it('rejects a missing If-Match precondition before querying the database', async () => {
    mocks.getHeader.mockReturnValue(undefined)
    vi.stubGlobal('getHeader', mocks.getHeader)
    mocks.createSupabaseServerClient.mockReturnValue({ from: vi.fn() })

    await expect(updateUserProfile(
      { context: {} } as any,
      { id: current.id } as any,
      current.id,
      { full_name: 'Name' },
    )).rejects.toMatchObject({ statusCode: 400, data: { error: { code: 'VALIDATION_ERROR' } } })

    expect(mocks.createSupabaseServerClient).not.toHaveBeenCalled()
  })

  it('returns conflict when the supplied ETag is stale', async () => {
    const staleQuery = makeQuery({ data: current, error: null })
    const from = vi.fn(() => staleQuery)
    mocks.createSupabaseServerClient.mockReturnValue({ from })
    mocks.getHeader.mockReturnValue('"2026-12-08T00:00:00+00:00"')
    vi.stubGlobal('getHeader', mocks.getHeader)

    await expect(updateUserProfile(
      { context: {} } as any,
      { id: current.id } as any,
      current.id,
      { full_name: 'Name' },
    )).rejects.toMatchObject({ statusCode: 409, data: { error: { code: 'CONFLICT' } } })

    expect(from).toHaveBeenCalledTimes(1)
  })

  it('does not issue any query for fields outside the profile allowlist', async () => {
    const from = vi.fn()
    mocks.createSupabaseServerClient.mockReturnValue({ from })
    vi.stubGlobal('getHeader', mocks.getHeader)

    await expect(updateUserProfile(
      { context: {} } as any,
      { id: current.id } as any,
      current.id,
      { role_id: 'platform-admin' },
    )).rejects.toMatchObject({ statusCode: 400, data: { error: { code: 'VALIDATION_ERROR' } } })

    expect(from).not.toHaveBeenCalled()
  })

  it('returns not found when the caller cannot see the requested row', async () => {
    const currentQuery = makeQuery({ data: null, error: null })
    mocks.createSupabaseServerClient.mockReturnValue({ from: vi.fn(() => currentQuery) })
    vi.stubGlobal('getHeader', mocks.getHeader)

    await expect(updateUserProfile(
      { context: {} } as any,
      { id: current.id } as any,
      current.id,
      { full_name: 'Name' },
    )).rejects.toMatchObject({ statusCode: 404, data: { error: { code: 'NOT_FOUND' } } })
  })
})
