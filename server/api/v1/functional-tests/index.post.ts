import { fail, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { commissioningRpc } from '../../../utils/commissioning'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'test.record')
  requireCsrf(event)
  const body = await readBody(event).catch(() => null) as Record<string, unknown> | null
  const allowed = ['reference_code','equipment_id','actual_test_date','test_result','notes','checklist']
  if (!body || Object.keys(body).some(k => !allowed.includes(k))
    || typeof body.reference_code !== 'string' || typeof body.equipment_id !== 'string'
    || typeof body.actual_test_date !== 'string' || !['LULUS','GAGAL','PENDING'].includes(String(body.test_result))
    || (body.notes !== undefined && typeof body.notes !== 'string')
    || (body.checklist !== undefined && (!Array.isArray(body.checklist) || body.checklist.length > 100))) {
    fail(event, 400, 'VALIDATION_ERROR', 'Data uji fungsi tidak valid.')
  }
  return commissioningRpc(event, identity, 'functional-tests.record.v1', body, 'record_functional_test', {
    p_reference_code: body.reference_code, p_equipment_id: body.equipment_id,
    p_actual_test_date: body.actual_test_date, p_test_result: body.test_result,
    p_notes: body.notes ?? null, p_test_doc_object_path: null, p_checklist: Array.isArray(body.checklist) ? body.checklist : [],
  }, 201)
})
