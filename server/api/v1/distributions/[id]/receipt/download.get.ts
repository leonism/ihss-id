import { fail, ok } from '../../../../../utils/auth-contract'
import { requireIdentity } from '../../../../../utils/identity'
import { requirePermission } from '../../../../../utils/rbac'
import { createSupabaseServerClient } from '../../../../../utils/supabase'
import { isDistributionUuid } from '../../../../../utils/distributions'

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  requirePermission(identity, 'distribution.read')
  const id = getRouterParam(event, 'id') || ''
  if (!isDistributionUuid(id)) fail(event, 400, 'VALIDATION_ERROR', 'ID distribusi tidak valid.')

  const supabase = createSupabaseServerClient(event)
  const { data: distribution, error: distributionError } = await supabase.from('distributions')
    .select('id, receipt_object_path')
    .eq('id', id)
    .maybeSingle()
  if (distributionError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Data tanda terima tidak dapat dimuat.')
  if (!distribution || !distribution.receipt_object_path) {
    fail(event, 404, 'NOT_FOUND', 'Dokumen tanda terima tidak tersedia.')
  }
  const { data: attachment, error: attachmentError } = await supabase.from('file_attachments')
    .select('file_name, mime_type, size_bytes, object_path')
    .eq('entity_type', 'DISTRIBUTION')
    .eq('entity_id', id)
    .eq('bucket', 'distribution-receipts')
    .eq('object_path', distribution.receipt_object_path)
    .maybeSingle()
  if (attachmentError) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Metadata tanda terima tidak dapat dimuat.')
  if (!attachment) fail(event, 404, 'NOT_FOUND', 'Dokumen tanda terima tidak tersedia.')

  const { data: signed, error: signedError } = await supabase.storage
    .from('distribution-receipts')
    .createSignedUrl(attachment.object_path, 300, { download: attachment.file_name })
  if (signedError || !signed?.signedUrl) fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Tautan unduhan tidak dapat dibuat.')
  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return ok(event, {
    download_url: signed.signedUrl,
    expires_in_seconds: 300,
    file_name: attachment.file_name,
    mime_type: attachment.mime_type,
    size_bytes: attachment.size_bytes,
  })
})
