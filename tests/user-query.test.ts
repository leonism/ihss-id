import { describe, expect, it } from 'vitest'
import { parseUserListQuery, UserQueryValidationError } from '../server/utils/user-query'

describe('parseUserListQuery', () => {
  it('applies the documented defaults', () => {
    expect(parseUserListQuery({})).toEqual({
      sort: '-created_at',
      page: 1,
      page_size: 25,
    })
  })

  it('accepts supported filters and descending sort', () => {
    expect(parseUserListQuery({
      role: 'FIELD_ENGINEER',
      facility_id: '20000000-0000-4000-8000-000000000001',
      region_id: '30000000-0000-4000-8000-000000000001',
      is_active: 'false',
      q: 'gerry leo',
      sort: '-full_name',
      page: '2',
      page_size: '50',
    })).toMatchObject({
      role: 'FIELD_ENGINEER',
      is_active: false,
      q: 'gerry leo',
      sort: '-full_name',
      page: 2,
      page_size: 50,
    })
  })

  it('rejects unknown filters, repeated parameters and unsupported roles', () => {
    for (const input of [
      { unexpected: 'value' },
      { page: ['1', '2'] },
      { role: 'ROOT' },
    ]) {
      expect(() => parseUserListQuery(input)).toThrow(UserQueryValidationError)
    }
  })

  it('accepts canonical PostgreSQL UUID values used by seed records', () => {
    expect(parseUserListQuery({
      facility_id: '20000000-0000-0000-0000-000000000001',
      region_id: '10000000-0000-0000-0000-000000000001',
    })).toMatchObject({
      facility_id: '20000000-0000-0000-0000-000000000001',
      region_id: '10000000-0000-0000-0000-000000000001',
    })
  })

  it('rejects malformed UUIDs and unsafe search syntax', () => {
    expect(() => parseUserListQuery({ facility_id: 'not-a-uuid' })).toThrow(UserQueryValidationError)
    expect(() => parseUserListQuery({ q: 'x%,is_active.eq.true' })).toThrow(UserQueryValidationError)
    expect(() => parseUserListQuery({ q: 'a'.repeat(101) })).toThrow(UserQueryValidationError)
  })

  it('rejects page sizes above the contract maximum instead of clamping', () => {
    expect(() => parseUserListQuery({ page_size: '101' })).toThrow(UserQueryValidationError)
  })

  it('accepts the documented sort fields only', () => {
    expect(() => parseUserListQuery({ sort: 'email' })).toThrow(UserQueryValidationError)
    expect(parseUserListQuery({ sort: 'full_name' }).sort).toBe('full_name')
  })
})
