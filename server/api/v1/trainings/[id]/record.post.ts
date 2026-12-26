import { fail, requireCsrf } from '../../../../utils/auth-contract'
import { requireIdentity } from '../../../../utils/identity'
import { requirePermission } from '../../../../utils/rbac'
import { commissioningRpc, requireCommissioningUuid } from '../../../../utils/commissioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'training.record')
  requireCsrf(event)
  const id = requireCommissioningUuid(getRouterParam(event, 'id'))
  const body = await readBody(event).catch(() => null) as Record<string, unknown> | null
  const allowed = ['actual_date','status','training_doc_object_path','notes','attendance']
  if (!body || Object.keys(body).some(k => !allowed.includes(k))
    || (body.actual_date !== null && body.actual_date !== undefined && typeof body.actual_date !== 'string')
    || !['MENUNGGU_JADWAL','TERJADWAL','LULUS','GAGAL','BELUM_DILAKSANAKAN'].includes(String(body.status))
    || (body.training_doc_object_path !== null && body.training_doc_object_path !== undefined && typeof body.training_doc_object_path !== 'string')
    || (body.notes !== undefined && typeof body.notes !== 'string')
    || (body.attendance !== undefined && (!Array.isArray(body.attendance) || body.attendance.length > 100))) fail(event, 400, 'VALIDATION_ERROR', 'Hasil pelatihan tidak valid.')
  const payload = { training_id: id, ...body }
  return commissioningRpc(event, identity, 'trainings.record.v1', payload, 'record_training', {
    p_training_id: id, p_actual_date: body.actual_date ?? null, p_status: body.status,
    p_training_doc_object_path: body.training_doc_object_path ?? null, p_notes: body.notes ?? null, p_attendance: Array.isArray(body.attendance) ? body.attendance : [],
  })
})
