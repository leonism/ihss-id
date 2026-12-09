import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { provisionUserAccount } from '../server/utils/user-provisioning-service'
import type { UserProvisioningPayload } from '../server/utils/user-provisioning'

const mocks = vi.hoisted(() => ({
  claimIdempotency: vi.fn(),
  releaseIdempotency: vi.fn(),
  createSupabaseServiceClient: vi.fn(),
  logStructuredEvent: vi.fn(),
  meta: vi.fn(),
  setHeader: vi.fn(),
  setResponseStatus: vi.fn(),
}))

vi.mock('../server/utils/idempotency', () => ({
  claimIdempotency: mocks.claimIdempotency,
  releaseIdempotency: mocks.releaseIdempotency,
}))
vi.mock('../server/utils/supabase', () => ({
  createSupabaseServiceClient: mocks.createSupabaseServiceClient,
}))
vi.mock('../server/utils/structured-log', () => ({
  logStructuredEvent: mocks.logStructuredEvent,
}))
vi.mock('../server/utils/auth-contract', () => ({
  meta: mocks.meta,
  fail: (_event: any, statusCode: number, code: string, message: string) => {
    const error: any = new Error(message)
    error.statusCode = statusCode
    error.data = { code, message }
    throw error
  },
}))

const actor = { id: 'a1000000-0000-0000-0000-000000000005' }
const claim = {
  status: 'CLAIMED',
  recordId: 'd1000000-0000-0000-0000-000000000001',
  claimToken: 'd2000000-0000-0000-0000-000000000001',
  leaseExpiresAt: '2026-12-09T00:01:00.000Z',
  expiresAt: '2026-12-10T00:00:00.000Z',
} as const
const payload: UserProvisioningPayload = {
  username: 'UAT-FA-010',
  full_name: 'UAT Facility Admin 10',
  email: 'uat-fa-010@ihss.test',
  phone: '+622100000010',
  role_name: 'FACILITY_ADMIN',
  facility_id: '20000000-0000-0000-0000-000000000001',
  region_id: null,
  jurisdictions: [],
  assignment_facility_ids: [],
}
const invitedUser = {
  id: '90000000-0000-0000-0000-000000000010',
  email: payload.email,
}
const createdUser = {
  success: true,
  data: { id: 'a1000000-0000-0000-0000-000000000010' },
  meta: { request_id: '11111111-1111-4111-8111-111111111111', timestamp: '2026-12-09T00:00:00.000Z' },
}

function installGlobals() {
  vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
  vi.stubGlobal('setResponseStatus', mocks.setResponseStatus)
  vi.stubGlobal('setHeader', mocks.setHeader)
}

function makeClient(options: {
  inviteError?: boolean
  inviteEmail?: string
  recordError?: boolean
  completeError?: boolean
} = {}) {
  const calls: string[] = []
  const rpc = vi.fn(async (name: string) => {
    calls.push(name)
    if (name === 'begin_user_provisioning') return { data: { saga_id: 's1000000-0000-0000-0000-000000000001' }, error: null }
    if (name === 'record_user_provisioning_auth_invite') {
      return options.recordError
        ? { data: null, error: { message: 'write failed', code: 'XX000' } }
        : { data: { status: 'AUTH_INVITED' }, error: null }
    }
    if (name === 'complete_user_provisioning') {
      return options.completeError
        ? { data: null, error: { message: 'commit outcome uncertain', code: 'XX000' } }
        : { data: createdUser, error: null }
    }
    if (name === 'mark_user_provisioning_reconciliation') {
      return { data: { status: 'RECONCILIATION_REQUIRED' }, error: null }
    }
    return { data: null, error: { code: 'PGRST202' } }
  })
  const inviteUserByEmail = vi.fn().mockResolvedValue(
    options.inviteError
      ? { data: { user: null }, error: { message: 'invite provider timeout' } }
      : { data: { user: { ...invitedUser, email: options.inviteEmail ?? invitedUser.email } }, error: null },
  )
  mocks.createSupabaseServiceClient.mockReturnValue({
    rpc,
    auth: { admin: { inviteUserByEmail } },
  })
  return { rpc, inviteUserByEmail, calls }
}

describe('provisionUserAccount', () => {
  beforeEach(() => {
    vi.resetAllMocks()
    vi.stubGlobal('createError', (input: any) => Object.assign(new Error(input.statusMessage), input))
    vi.stubGlobal('setResponseStatus', mocks.setResponseStatus)
    vi.stubGlobal('setHeader', mocks.setHeader)
    vi.stubGlobal('useRuntimeConfig', () => ({ public: { appUrl: 'https://ihss.example.test' } }))
    mocks.claimIdempotency.mockResolvedValue(claim)
    mocks.releaseIdempotency.mockResolvedValue('RETRYABLE')
    mocks.meta.mockReturnValue({
      request_id: '11111111-1111-4111-8111-111111111111',
      timestamp: '2026-12-09T00:00:00.000Z',
    })
  })

  afterEach(() => vi.unstubAllGlobals())

  it('invites only after database saga and idempotency claim, then commits profile and replay response', async () => {
    const client = makeClient()
    const event = { context: {} } as any

    const result = await provisionUserAccount(event, actor, payload, 'request-key-0001')

    expect(mocks.claimIdempotency).toHaveBeenCalledWith(
      event,
      actor,
      'users.create.v1',
      'request-key-0001',
      payload,
    )
    expect(client.calls).toEqual([
      'begin_user_provisioning',
      'record_user_provisioning_auth_invite',
      'complete_user_provisioning',
    ])
    expect(client.inviteUserByEmail).toHaveBeenCalledWith(payload.email, {
      redirectTo: 'https://ihss.example.test/auth/callback?next=%2Fchange-password',
      data: { username: payload.username, full_name: payload.full_name },
    })
    expect(client.rpc).toHaveBeenCalledWith('complete_user_provisioning', {
      p_saga_id: 's1000000-0000-0000-0000-000000000001',
      p_response_meta: mocks.meta.mock.results[0].value,
    })
    expect(result).toEqual(createdUser)
    expect(mocks.setResponseStatus).toHaveBeenCalledWith(event, 201)
    expect(mocks.setHeader).toHaveBeenCalledWith(event, 'Location', '/api/v1/users/a1000000-0000-0000-0000-000000000010')
    expect(mocks.releaseIdempotency).not.toHaveBeenCalled()
  })

  it('replays a completed request without calling Auth or the database again', async () => {
    mocks.claimIdempotency.mockResolvedValue({
      status: 'REPLAY',
      recordId: claim.recordId,
      responseStatus: 201,
      responseBody: createdUser,
      completedAt: '2026-12-09T00:00:00.000Z',
    })
    const event = { context: {} } as any

    const result = await provisionUserAccount(event, actor, payload, 'request-key-0001')

    expect(mocks.createSupabaseServiceClient).not.toHaveBeenCalled()
    expect(result).toEqual(createdUser)
    expect(mocks.setResponseStatus).toHaveBeenCalledWith(event, 201)
  })

  it('rejects an idempotency conflict without creating an Auth invite', async () => {
    mocks.claimIdempotency.mockResolvedValue({ status: 'CONFLICT', recordId: claim.recordId })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 409, data: { code: 'CONFLICT' } })

    expect(mocks.createSupabaseServiceClient).not.toHaveBeenCalled()
  })

  it('does not re-invite an in-progress request', async () => {
    mocks.claimIdempotency.mockResolvedValue({
      status: 'IN_PROGRESS',
      recordId: claim.recordId,
      retryAfterSeconds: 8,
    })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 409, data: { code: 'IN_PROGRESS' } })

    expect(mocks.createSupabaseServiceClient).not.toHaveBeenCalled()
  })

  it('does not retry a request quarantined for reconciliation', async () => {
    mocks.claimIdempotency.mockResolvedValue({
      status: 'RECONCILIATION_REQUIRED',
      recordId: claim.recordId,
      failureCode: 'AUTH_INVITE_OUTCOME_UNKNOWN',
    })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 409, data: { code: 'RECONCILIATION_REQUIRED' } })

    expect(mocks.createSupabaseServiceClient).not.toHaveBeenCalled()
  })

  it('safely releases the idempotency claim if the saga cannot begin before Auth', async () => {
    mocks.createSupabaseServiceClient.mockReturnValue({
      rpc: vi.fn().mockResolvedValue({ data: null, error: { code: '23505', message: 'USER_DUPLICATE_EMAIL' } }),
      auth: { admin: { inviteUserByEmail: vi.fn() } },
    })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 409, data: { code: 'DUPLICATE_RECORD' } })

    expect(mocks.releaseIdempotency).toHaveBeenCalledWith(
      expect.anything(),
      claim,
      true,
      'PROVISIONING_PRE_INVITE_FAILED',
    )
    const client = mocks.createSupabaseServiceClient.mock.results[0].value
    expect(client.auth.admin.inviteUserByEmail).not.toHaveBeenCalled()
  })

  it('quarantines an uncertain Auth invitation outcome and never completes the profile', async () => {
    const client = makeClient({ inviteError: true })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 503, data: { code: 'RECONCILIATION_REQUIRED' } })

    expect(client.calls).toEqual([
      'begin_user_provisioning',
      'mark_user_provisioning_reconciliation',
    ])
    expect(client.inviteUserByEmail).toHaveBeenCalledOnce()
    expect(mocks.releaseIdempotency).not.toHaveBeenCalled()
  })

  it('quarantines if Auth succeeds but the Auth ID cannot be durably recorded', async () => {
    const client = makeClient({ recordError: true })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 503, data: { code: 'RECONCILIATION_REQUIRED' } })

    expect(client.calls).toEqual([
      'begin_user_provisioning',
      'record_user_provisioning_auth_invite',
      'mark_user_provisioning_reconciliation',
    ])
    expect(client.inviteUserByEmail).toHaveBeenCalledOnce()
  })

  it('quarantines if the Auth profile exists but the Postgres profile commit is uncertain', async () => {
    const client = makeClient({ completeError: true })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 503, data: { code: 'RECONCILIATION_REQUIRED' } })

    expect(client.calls).toEqual([
      'begin_user_provisioning',
      'record_user_provisioning_auth_invite',
      'complete_user_provisioning',
      'mark_user_provisioning_reconciliation',
    ])
    expect(client.inviteUserByEmail).toHaveBeenCalledOnce()
  })

  it('quarantines an Auth response whose email does not match the reservation', async () => {
    const client = makeClient({ inviteEmail: 'different@ihss.test' })

    await expect(provisionUserAccount({ context: {} } as any, actor, payload, 'request-key-0001'))
      .rejects.toMatchObject({ statusCode: 503, data: { code: 'RECONCILIATION_REQUIRED' } })

    expect(client.calls).toEqual([
      'begin_user_provisioning',
      'mark_user_provisioning_reconciliation',
    ])
    expect(client.rpc).toHaveBeenCalledWith('mark_user_provisioning_reconciliation', expect.objectContaining({
      p_auth_user_id: invitedUser.id,
      p_failure_code: 'AUTH_INVITE_OUTCOME_UNKNOWN',
    }))
  })
})
