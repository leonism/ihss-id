import { fail, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { commissioningRpc, requireCommissioningUuid } from '../../../../utils/commissioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'handover.complete')
  requireCsrf(event)
  const id = requireCommissioningUuid(getRouterParam(event, 'id'))
  const body = await readBody(event).catch(() => null) as Record<string, unknown> | null
  const allowed = ['sttb_object_path','basto_object_path','ba_aspak_object_path']
  if (!body) fail(event, 400, 'VALIDATION_ERROR', 'Tiga dokumen serah terima wajib diregistrasi.')
  if (Object.keys(body).length !== 3 || Object.keys(body).some(k => !allowed.includes(k))
    || allowed.some(k => typeof body[k] !== 'string')) fail(event, 400, 'VALIDATION_ERROR', 'Tiga dokumen serah terima wajib diregistrasi.')
  return commissioningRpc(event, identity, 'handovers.complete.v1', { handover_id: id, ...body }, 'complete_handover', {
    p_handover_id: id, p_sttb_object_path: body.sttb_object_path,
    p_basto_object_path: body.basto_object_path, p_ba_aspak_object_path: body.ba_aspak_object_path,
  })
})
