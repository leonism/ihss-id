import type { H3Event } from 'h3'
import { meta } from './auth-contract'
import type { AppIdentity } from './identity'
import { claimIdempotency, releaseIdempotency } from './idempotency'
import type { UserProvisioningPayload } from './user-provisioning'
import { createSupabaseServiceClient } from './supabase'
import { logStructuredEvent } from './structured-log'

type ClaimedIdempotency = Extract<
  Awaited<ReturnType<typeof claimIdempotency>>,
  { status: 'CLAIMED' }
>

type InvitedIdentity = {
  id: string
  email: string | null
}

function errorMessage(error: unknown): string {
  return error && typeof error === 'object' && 'message' in error && typeof error.message === 'string'
    ? error.message
    : ''
}

function errorCode(error: unknown): string {
  return error && typeof error === 'object' && 'code' in error && typeof error.code === 'string'
    ? error.code
    : ''
}

function duplicateProvisioningError(error: unknown): boolean {
  const message = errorMessage(error)
  return errorCode(error) === '23505'
    || message.includes('USER_DUPLICATE_USERNAME')
    || message.includes('USER_DUPLICATE_EMAIL')
    || message.includes('user_provisioning_sagas_email_key')
    || message.includes('user_provisioning_sagas_username_key')
    || message.includes('users_username_key')
    || message.includes('users_email_key')
}

function forbiddenProvisioningError(error: unknown): boolean {
  const message = errorMessage(error)
  return errorCode(error) === '42501'
    || message.includes('USER_PROVISIONING_ACTOR_FORBIDDEN')
    || message.includes('USER_PROVISIONING_SUPER_ADMIN_REQUIRED')
    || message.includes('USER_PROVISIONING_SERVICE_ROLE_REQUIRED')
}

async function releaseBeforeAuth(
  event: H3Event,
  claim: ClaimedIdempotency,
  failureCode: string,
): Promise<void> {
  try {
    // begin_user_provisioning has no external side effect. An RPC error rolls
    // its transaction back, so this failure can safely be retried.
    await releaseIdempotency(event, claim, true, failureCode)
  } catch {
    logStructuredEvent(event, 'error', 'users.provisioning_claim_release_failed', {
      module: 'users',
      operation: 'provisioning_release',
      error_code: 'IDEMPOTENCY_STORE_UNAVAILABLE',
      actor_type: 'SYSTEM',
    })
  }
}

async function markForReconciliation(
  event: H3Event,
  service: ReturnType<typeof createSupabaseServiceClient>,
  sagaId: string,
  authUserId: string | null,
  failureCode: string,
): Promise<void> {
  try {
    const { error } = await service.rpc('mark_user_provisioning_reconciliation', {
      p_saga_id: sagaId,
      p_auth_user_id: authUserId,
      p_failure_code: failureCode,
    })
    if (error) throw error
  } catch {
    // Do not log Supabase/PostgREST messages or user data. An expired idempotency
    // lease is still quarantined by the database claim RPC, and the saga remains
    // visible to reconciliation through its pending state and expired lease.
    logStructuredEvent(event, 'error', 'users.provisioning_reconciliation_write_failed', {
      module: 'users',
      operation: 'provisioning_reconciliation',
      error_code: 'RECONCILIATION_STATE_WRITE_FAILED',
      actor_type: 'SYSTEM',
    })
  }
}

function buildInviteRedirectUrl(event: H3Event): string {
  const config = useRuntimeConfig(event)
  const appUrl = new URL(String(config.public.appUrl || ''))
  const isLocalHttp = appUrl.protocol === 'http:'
    && ['localhost', '127.0.0.1', '[::1]'].includes(appUrl.hostname)
  if (appUrl.username || appUrl.password || appUrl.pathname !== '/' || appUrl.search || appUrl.hash
    || (appUrl.protocol !== 'https:' && !isLocalHttp)) {
    throw new TypeError('Application invite redirect URL is not configured safely.')
  }
  const redirectTo = new URL('/auth/callback', appUrl)
  redirectTo.searchParams.set('next', '/change-password')
  return redirectTo.toString()
}

function dependencyUnavailable(message: string) {
  return createError({
    statusCode: 503,
    statusMessage: 'DEPENDENCY_UNAVAILABLE',
    data: { code: 'DEPENDENCY_UNAVAILABLE', message },
  })
}

export async function provisionUserAccount(
  event: H3Event,
  identity: Pick<AppIdentity, 'id'>,
  payload: UserProvisioningPayload,
  idempotencyKey: string,
) {
  let decision: Awaited<ReturnType<typeof claimIdempotency>>
  try {
    decision = await claimIdempotency(event, identity, 'users.create.v1', idempotencyKey, payload)
  } catch (error) {
    if (error instanceof TypeError) {
      throw createError({
        statusCode: 400,
        statusMessage: 'VALIDATION_ERROR',
        data: { code: 'VALIDATION_ERROR', message: 'Header Idempotency-Key tidak valid.' },
      })
    }
    throw dependencyUnavailable('Layanan provisioning belum tersedia.')
  }

  if (decision.status === 'REPLAY') {
    setResponseStatus(event, decision.responseStatus)
    const response = decision.responseBody && typeof decision.responseBody === 'object' && !Array.isArray(decision.responseBody)
      ? decision.responseBody as unknown as Record<string, unknown>
      : {}
    const responseData = response.data && typeof response.data === 'object'
      ? response.data as Record<string, unknown>
      : {}
    if (typeof responseData.id === 'string') {
      setHeader(event, 'Location', `/api/v1/users/${responseData.id}`)
    }
    setHeader(event, 'Cache-Control', 'no-store')
    return response
  }
  if (decision.status === 'CONFLICT') {
    throw createError({
      statusCode: 409,
      statusMessage: 'CONFLICT',
      data: { code: 'CONFLICT', message: 'Idempotency-Key telah digunakan untuk data permintaan yang berbeda.' },
    })
  }
  if (decision.status === 'IN_PROGRESS') {
    setHeader(event, 'Retry-After', decision.retryAfterSeconds)
    throw createError({
      statusCode: 409,
      statusMessage: 'IN_PROGRESS',
      data: { code: 'IN_PROGRESS', message: 'Permintaan provisioning masih diproses.' },
    })
  }
  if (decision.status === 'RECONCILIATION_REQUIRED') {
    throw createError({
      statusCode: 409,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Permintaan sebelumnya memerlukan rekonsiliasi admin. Jangan kirim undangan ulang.' },
    })
  }

  let redirectTo: string
  try {
    redirectTo = buildInviteRedirectUrl(event)
  } catch {
    await releaseBeforeAuth(event, decision, 'INVITE_REDIRECT_NOT_CONFIGURED')
    throw dependencyUnavailable('Alamat aktivasi akun belum dikonfigurasi.')
  }

  let service: ReturnType<typeof createSupabaseServiceClient>
  try {
    service = createSupabaseServiceClient(event)
  } catch {
    await releaseBeforeAuth(event, decision, 'PROVISIONING_SERVICE_UNAVAILABLE')
    throw dependencyUnavailable('Layanan provisioning belum tersedia.')
  }

  let beginData: unknown = null
  let beginError: unknown = null
  try {
    const result = await service.rpc('begin_user_provisioning', {
      p_idempotency_record_id: decision.recordId,
      p_claim_token: decision.claimToken,
      p_actor_user_id: identity.id,
      p_payload: payload,
    })
    beginData = result.data
    beginError = result.error
  } catch (error) {
    beginError = error
  }

  const sagaId = beginData && typeof beginData === 'object' && 'saga_id' in beginData
    && typeof beginData.saga_id === 'string'
    ? beginData.saga_id
    : null

  if (beginError || !sagaId) {
    await releaseBeforeAuth(event, decision, 'PROVISIONING_PRE_INVITE_FAILED')
    if (duplicateProvisioningError(beginError)) {
      throw createError({
        statusCode: 409,
        statusMessage: 'DUPLICATE_RECORD',
        data: { code: 'DUPLICATE_RECORD', message: 'Username atau email sudah digunakan.' },
      })
    }
    if (forbiddenProvisioningError(beginError)) {
      throw createError({
        statusCode: 403,
        statusMessage: 'FORBIDDEN',
        data: { code: 'FORBIDDEN', message: 'Aksi provisioning tidak diizinkan.' },
      })
    }
    if (beginError && ['22023', '23503', '23514'].includes(errorCode(beginError))) {
      throw createError({
        statusCode: 422,
        statusMessage: 'BUSINESS_RULE_VIOLATION',
        data: { code: 'BUSINESS_RULE_VIOLATION', message: 'Data pengguna atau cakupan akses tidak memenuhi aturan.' },
      })
    }
    throw dependencyUnavailable('Pemeriksaan provisioning belum dapat diselesaikan. Permintaan aman untuk dicoba kembali dengan Idempotency-Key yang sama.')
  }

  let invitedUser: InvitedIdentity | null = null
  let invitationFailed = false
  try {
    const { data, error } = await service.auth.admin.inviteUserByEmail(payload.email, {
      redirectTo: redirectTo.toString(),
      data: {
        username: payload.username,
        full_name: payload.full_name,
      },
    })
    if (error || !data.user?.id) {
      invitationFailed = true
    } else {
      invitedUser = {
        id: data.user.id,
        email: data.user.email || null,
      }
    }
  } catch {
    invitationFailed = true
  }

  if (invitationFailed || !invitedUser || invitedUser.email?.trim().toLowerCase() !== payload.email) {
    await markForReconciliation(event, service, sagaId, invitedUser?.id || null, 'AUTH_INVITE_OUTCOME_UNKNOWN')
    throw createError({
      statusCode: 503,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Status undangan Auth belum dapat dipastikan. Periksa rekonsiliasi sebelum mencoba lagi.' },
    })
  }

  let inviteRecordFailed = false
  try {
    const { error } = await service.rpc('record_user_provisioning_auth_invite', {
      p_saga_id: sagaId,
      p_auth_user_id: invitedUser.id,
    })
    inviteRecordFailed = Boolean(error)
  } catch {
    inviteRecordFailed = true
  }
  if (inviteRecordFailed) {
    await markForReconciliation(event, service, sagaId, invitedUser.id, 'AUTH_ID_PERSIST_FAILED')
    throw createError({
      statusCode: 503,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Undangan telah diproses, tetapi identitas Auth belum tercatat. Perlu rekonsiliasi admin.' },
    })
  }

  let completed: unknown = null
  let completionFailed = false
  try {
    const result = await service.rpc('complete_user_provisioning', {
      p_saga_id: sagaId,
      p_response_meta: meta(event),
    })
    completed = result.data
    completionFailed = Boolean(result.error)
  } catch {
    completionFailed = true
  }

  const completedData = completed && typeof completed === 'object' && 'data' in completed
    && completed.data && typeof completed.data === 'object'
    ? completed.data as Record<string, unknown>
    : null

  if (completionFailed || !completedData || typeof completedData.id !== 'string') {
    await markForReconciliation(event, service, sagaId, invitedUser.id, 'PROFILE_COMMIT_FAILED')
    throw createError({
      statusCode: 503,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Undangan Auth telah dibuat, tetapi profil aplikasi belum dapat dipastikan. Perlu rekonsiliasi admin.' },
    })
  }

  setResponseStatus(event, 201)
  setHeader(event, 'Location', `/api/v1/users/${completedData.id}`)
  setHeader(event, 'Cache-Control', 'no-store')
  return completed
}
