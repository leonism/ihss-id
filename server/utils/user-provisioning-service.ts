import type { H3Event } from 'h3'
import type { AppIdentity } from './identity'
import { claimIdempotency, releaseIdempotency } from './idempotency'
import type { UserProvisioningPayload } from './user-provisioning'
import { createSupabaseServiceClient } from './supabase'
import { logStructuredEvent } from './structured-log'

type RpcFailure = { code?: string; message?: string }

function rpcMessage(error: unknown): string {
  return error && typeof error === 'object' && 'message' in error && typeof error.message === 'string'
    ? error.message
    : ''
}

function duplicateProvisioningError(error: unknown): boolean {
  const message = rpcMessage(error)
  return message.includes('USER_DUPLICATE_USERNAME')
    || message.includes('USER_DUPLICATE_EMAIL')
    || message.includes('user_provisioning_sagas_email_key')
    || message.includes('user_provisioning_sagas_username_key')
    || message.includes('users_username_key')
    || message.includes('users_email_key')
}

function forbiddenProvisioningError(error: unknown): boolean {
  const message = rpcMessage(error)
  return message.includes('USER_PROVISIONING_ACTOR_FORBIDDEN')
    || message.includes('USER_PROVISIONING_SUPER_ADMIN_REQUIRED')
    || message.includes('USER_PROVISIONING_SERVICE_ROLE_REQUIRED')
    || message.includes('USER_PROVISIONING_SUPER_ADMIN_REQUIRED')
}

async function releaseBeforeAuth(
  event: H3Event,
  claim: Extract<Awaited<ReturnType<typeof claimIdempotency>>, { status: 'CLAIMED' }>,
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

async function requireReconciliation(
  event: H3Event,
  service: ReturnType<typeof createSupabaseServiceClient>,
  sagaId: string,
  authUserId: string | null,
  failureCode: string,
): Promise<void> {
  const { error } = await service.rpc('mark_user_provisioning_reconciliation', {
    p_saga_id: sagaId,
    p_auth_user_id: authUserId,
    p_failure_code: failureCode,
  })
  if (error) {
    logStructuredEvent(event, 'error', 'users.provisioning_reconciliation_write_failed', {
      module: 'users',
      operation: 'provisioning_reconciliation',
      error_code: 'RECONCILIATION_STATE_WRITE_FAILED',
      actor_type: 'SYSTEM',
    })
  }
}

export async function provisionUserAccount(
  event: H3Event,
  identity: Pick<AppIdentity, 'id'>,
  payload: UserProvisioningPayload,
  idempotencyKey: string,
) {
  let decision: Awaited<ReturnType<typeof claimIdempotency>>
  try {
    decision = await claimIdempotency(event, identity as AppIdentity, 'users.create.v1', idempotencyKey, payload)
  } catch (error) {
    if (error instanceof TypeError) {
      throw createError({
        statusCode: 400,
        statusMessage: 'VALIDATION_ERROR',
        data: { code: 'VALIDATION_ERROR', message: 'Header Idempotency-Key tidak valid.' },
      })
    }
    throw createError({
      statusCode: 503,
      statusMessage: 'DEPENDENCY_UNAVAILABLE',
      data: { code: 'DEPENDENCY_UNAVAILABLE', message: 'Layanan provisioning belum tersedia.' },
    })
  }

  if (decision.status === 'REPLAY') {
    setResponseStatus(event, decision.responseStatus)
    const response = decision.responseBody as Record<string, unknown>
    const userId = response && typeof response === 'object'
      ? ((response.data as Record<string, unknown> | undefined)?.id)
      : undefined
    if (typeof userId === 'string') setHeader(event, 'Location', `/api/v1/users/${userId}`)
    setHeader(event, 'Cache-Control', 'no-store')
    return response
  }
  if (decision.status === 'CONFLICT') {
    throw createError({ statusCode: 409, statusMessage: 'CONFLICT', data: { code: 'CONFLICT', message: 'Idempotency-Key telah digunakan untuk data permintaan yang berbeda.' } })
  }
  if (decision.status === 'IN_PROGRESS') {
    setHeader(event, 'Retry-After', decision.retryAfterSeconds)
    throw createError({ statusCode: 409, statusMessage: 'IN_PROGRESS', data: { code: 'IN_PROGRESS', message: 'Permintaan provisioning masih diproses.' } })
  }
  if (decision.status === 'RECONCILIATION_REQUIRED') {
    throw createError({ statusCode: 409, statusMessage: 'RECONCILIATION_REQUIRED', data: { code: 'RECONCILIATION_REQUIRED', message: 'Permintaan sebelumnya memerlukan rekonsiliasi admin. Jangan kirim undangan ulang.' } })
  }

  const service = createSupabaseServiceClient(event)
  const { data: beginData, error: beginError } = await service.rpc('begin_user_provisioning', {
    p_idempotency_record_id: decision.recordId,
    p_claim_token: decision.claimToken,
    p_actor_user_id: identity.id,
    p_payload: payload,
  })

  if (beginError || !beginData || typeof beginData !== 'object' || typeof (beginData as any).saga_id !== 'string') {
    await releaseBeforeAuth(event, decision, 'PROVISIONING_PRE_INVITE_FAILED')
    if (duplicateProvisioningError(beginError)) {
      throw createError({ statusCode: 409, statusMessage: 'DUPLICATE_RECORD', data: { code: 'DUPLICATE_RECORD', message: 'Username atau email sudah digunakan.' } })
    }
    if (forbiddenProvisioningError(beginError)) {
      throw createError({ statusCode: 403, statusMessage: 'FORBIDDEN', data: { code: 'FORBIDDEN', message: 'Aksi provisioning tidak diizinkan.' } })
    }
    throw createError({ statusCode: 422, statusMessage: 'BUSINESS_RULE_VIOLATION', data: { code: 'BUSINESS_RULE_VIOLATION', message: 'Data pengguna atau cakupan akses tidak memenuhi aturan.' } })
  }

  const sagaId = (beginData as { saga_id: string }).saga_id
  const invitation = await service.auth.admin.inviteUserByEmail(payload.email, {
    data: {
      username: payload.username,
      full_name: payload.full_name,
    },
  }).catch(() => ({ data: null, error: new Error('AUTH_INVITE_OUTCOME_UNKNOWN') }))

  const invitedUser = invitation.data?.user
  if (invitation.error || !invitedUser?.id || invitedUser.email?.trim().toLowerCase() !== payload.email) {
    await requireReconciliation(event, service, sagaId, invitedUser?.id || null, 'AUTH_INVITE_OUTCOME_UNKNOWN')
    throw createError({
      statusCode: 503,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Status undangan Auth belum dapat dipastikan. Periksa rekonsiliasi sebelum mencoba lagi.' },
    })
  }

  const { error: inviteRecordError } = await service.rpc('record_user_provisioning_auth_invite', {
    p_saga_id: sagaId,
    p_auth_user_id: invitedUser.id,
  })
  if (inviteRecordError) {
    await requireReconciliation(event, service, sagaId, invitedUser.id, 'AUTH_ID_PERSIST_FAILED')
    throw createError({
      statusCode: 503,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Undangan telah diproses, tetapi identitas Auth belum tercatat. Perlu rekonsiliasi admin.' },
    })
  }

  const { data: completed, error: completeError } = await service.rpc('complete_user_provisioning', {
    p_saga_id: sagaId,
    p_response_meta: metaForProvisioning(event),
  })
  if (completeError || !completed || typeof completed !== 'object') {
    await requireReconciliation(event, service, sagaId, invitedUser.id, 'PROFILE_COMMIT_FAILED')
    throw createError({
      statusCode: 503,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Undangan Auth telah dibuat, tetapi profil aplikasi belum dapat dipastikan. Perlu rekonsiliasi admin.' },
    })
  }

  const result = completed as { data?: { id?: unknown } }
  if (typeof result.data?.id !== 'string') {
    await requireReconciliation(event, service, sagaId, invitedUser.id, 'PROFILE_RESPONSE_INVALID')
    throw createError({
      statusCode: 503,
      statusMessage: 'RECONCILIATION_REQUIRED',
      data: { code: 'RECONCILIATION_REQUIRED', message: 'Hasil provisioning belum dapat diverifikasi. Perlu rekonsiliasi admin.' },
    })
  }

  setResponseStatus(event, 201)
  setHeader(event, 'Location', `/api/v1/users/${result.data.id}`)
  setHeader(event, 'Cache-Control', 'no-store')
  return completed
}

function metaForProvisioning(event: H3Event) {
  const requestId = String((event.context as any).requestId || '')
  return {
    request_id: requestId,
    timestamp: new Date().toISOString(),
  }
}
