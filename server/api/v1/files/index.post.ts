import { fail, meta, requireCsrf } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { requirePermission } from '../../../utils/rbac'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { claimIdempotency, completeIdempotency, releaseIdempotency } from '../../../utils/idempotency'
import type { IdempotencyClaim, IdempotencyDecision } from '../../../utils/idempotency'

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const TYPES={
 TICKET_EVIDENCE:{entity:'TICKET',bucket:'evidence',permission:'ticket.create',status:['PENDING']},
 TICKET_MESSAGE:{entity:'TICKET',bucket:'evidence',permission:'ticket.message',status:['PENDING','ON_PROGRESS']},
 TICKET_BA_PENYELESAIAN:{entity:'TICKET',bucket:'service-reports',permission:'ticket.resolve',status:['ON_PROGRESS']},
 PM_PROOF:{entity:'PM',bucket:'pm-proofs',permission:'pm.complete',status:['BELUM_SELESAI']},
} as const
function safeFilename(input:string){const name=input.split(/[\\/]/).pop()||'';if(!name||name.length>120||! /^[\p{L}\p{N}][\p{L}\p{N} ._()-]*\.(pdf|jpe?g|png)$/iu.test(name))return null;return name}
async function sha256(bytes:Uint8Array){const copy=new Uint8Array(bytes);const digest=await crypto.subtle.digest('SHA-256',copy.buffer);return Array.from(new Uint8Array(digest)).map(v=>v.toString(16).padStart(2,'0')).join('')}
function signatureOk(bytes:Uint8Array,mime:string){if(mime==='application/pdf')return bytes.length>=5&&String.fromCharCode(...bytes.slice(0,5))==='%PDF-';if(mime==='image/jpeg')return bytes.length>=3&&bytes[0]===0xff&&bytes[1]===0xd8&&bytes[2]===0xff;if(mime==='image/png')return bytes.length>=8&&[137,80,78,71,13,10,26,10].every((v,i)=>bytes[i]===v);return false}
export default defineEventHandler(async(event)=>{
 const identity=await requireIdentity(event);requireCsrf(event)
 const parts=await readMultipartFormData(event)
 if(!parts||parts.length<2)fail(event,400,'VALIDATION_ERROR','Unggah satu file dan field entity_type, entity_id, document_type.')
 const fields=new Map<string,string>();const files=parts.filter(p=>p.filename)
 for(const p of parts){if(p.filename)continue;if(!p.name||!p.data)fail(event,400,'VALIDATION_ERROR','Field unggahan tidak valid.');fields.set(p.name,new TextDecoder().decode(p.data))}
 if(files.length!==1||parts.length!==fields.size+1||fields.size!==3||[...fields.keys()].some(k=>!['entity_type','entity_id','document_type'].includes(k)))fail(event,400,'VALIDATION_ERROR','Unggah tepat satu file dengan field yang diwajibkan.')
 const entityType=fields.get('entity_type')||'',entityId=fields.get('entity_id')||'',documentType=fields.get('document_type')||''
 if(!UUID.test(entityId))fail(event,400,'VALIDATION_ERROR','ID entitas tidak valid.')
 const config=TYPES[documentType as keyof typeof TYPES]
 if(!config||config.entity!==entityType)fail(event,400,'VALIDATION_ERROR','Jenis dokumen tidak sesuai dengan entitas.')
 requirePermission(identity,config.permission)
 const file=files[0]
 if(!file)fail(event,400,'VALIDATION_ERROR','File unggahan tidak ditemukan.')
 const filename=safeFilename(file.filename||'');const mime=file.type||''
 if(!filename)fail(event,400,'VALIDATION_ERROR','Nama file tidak valid.')
 if(!['application/pdf','image/jpeg','image/png'].includes(mime))fail(event,415,'UNSUPPORTED_MEDIA_TYPE','Hanya PDF, JPEG, atau PNG yang didukung.')
 if(!file.data||file.data.length<1)fail(event,400,'VALIDATION_ERROR','File kosong atau tidak valid.')
 if(file.data.length>5*1024*1024)fail(event,413,'PAYLOAD_TOO_LARGE','Ukuran file melebihi 5 MiB.')
 const extension=filename.split('.').pop()?.toLowerCase()
 if((extension==='pdf'&&mime!=='application/pdf')||(['jpg','jpeg'].includes(extension||'')&&mime!=='image/jpeg')||(extension==='png'&&mime!=='image/png')||!signatureOk(file.data,mime))fail(event,415,'UNSUPPORTED_MEDIA_TYPE','Ekstensi, MIME, dan signature file tidak cocok.')
 const supabase=createSupabaseServerClient(event)
 let entityStatus:string|null=null
 if(entityType==='TICKET'){
  const {data,error}=await supabase.from('fault_tickets').select('id,status').eq('id',entityId).maybeSingle()
  if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Tiket tidak dapat diverifikasi.')
  if(!data)fail(event,404,'NOT_FOUND','Tiket tidak ditemukan atau berada di luar cakupan Anda.')
  entityStatus=data.status
 }else{
  const {data,error}=await supabase.from('maintenance_schedules').select('id,status').eq('id',entityId).maybeSingle()
  if(error)fail(event,503,'DEPENDENCY_UNAVAILABLE','Jadwal pemeliharaan tidak dapat diverifikasi.')
  if(!data)fail(event,404,'NOT_FOUND','Jadwal tidak ditemukan atau berada di luar cakupan Anda.')
  entityStatus=data.status
 }
 if(!config.status.includes(entityStatus as never))fail(event,409,'INVALID_TRANSITION','Dokumen tidak dapat diunggah pada status entitas saat ini.')
 const checksum=await sha256(file.data)
 const payload={entity_type:entityType,entity_id:entityId,document_type:documentType,filename,mime,size:file.data.length,checksum}
 const key=getHeader(event,'idempotency-key');if(!key)fail(event,400,'VALIDATION_ERROR','Header Idempotency-Key wajib diisi.')
 let decision:IdempotencyDecision
 try{decision=await claimIdempotency(event,identity,'files.upload.v1',key,payload)}
 catch(error){if(error instanceof TypeError)fail(event,400,'VALIDATION_ERROR','Idempotency-Key tidak valid.');fail(event,503,'DEPENDENCY_UNAVAILABLE','Layanan unggah tidak tersedia.')}
 if(decision.status==='REPLAY'){setResponseStatus(event,decision.responseStatus);setHeader(event,'Cache-Control','private, no-store, max-age=0');return decision.responseBody}
 if(decision.status==='CONFLICT')fail(event,409,'CONFLICT','Idempotency-Key digunakan untuk file berbeda.')
 if(decision.status==='IN_PROGRESS'){setHeader(event,'Retry-After',decision.retryAfterSeconds);fail(event,409,'IN_PROGRESS','Unggah masih diproses.')}
 if(decision.status==='RECONCILIATION_REQUIRED')fail(event,409,'RECONCILIATION_REQUIRED','Unggah sebelumnya memerlukan rekonsiliasi. Jangan unggah ulang dengan kunci baru.')
 const claim=decision as IdempotencyClaim
 const uploadId=crypto.randomUUID()
 const storedFilename=documentType+'__'+uploadId+'__'+filename
 const objectPath=entityType+'/'+entityId+'/'+uploadId+'-'+storedFilename
 const bytes=new Uint8Array(file.data)
 const blob=new Blob([bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength)],{type:mime})
 const {error:uploadError}=await supabase.storage.from(config.bucket).upload(objectPath,blob,{contentType:mime,upsert:false})
 if(uploadError){try{await releaseIdempotency(event,claim,false,'FILE_UPLOAD_OUTCOME_UNKNOWN')}catch{};fail(event,503,'RECONCILIATION_REQUIRED','Hasil unggahan belum dapat dipastikan. Periksa daftar file sebelum mencoba kembali.')}
 const {data:attachment,error:attachmentError}=await supabase.from('file_attachments').insert({
  uploaded_by:identity.id,entity_type:entityType,entity_id:entityId,bucket:config.bucket,
  object_path:objectPath,file_name:storedFilename,mime_type:mime,size_bytes:file.data.length,checksum_sha256:checksum,
 }).select('id,entity_type,entity_id,bucket,object_path,file_name,mime_type,size_bytes,created_at').single()
 if(attachmentError||!attachment){try{await releaseIdempotency(event,claim,false,'FILE_METADATA_RECONCILIATION_REQUIRED')}catch{};fail(event,503,'RECONCILIATION_REQUIRED','Objek telah diunggah tetapi metadata belum dapat dipastikan. Jangan unggah ulang.')}
 if(documentType==='TICKET_EVIDENCE'){
  const {error}=await supabase.rpc('attach_ticket_evidence',{p_ticket_id:entityId,p_object_path:objectPath})
  if(error){try{await releaseIdempotency(event,claim,false,'TICKET_EVIDENCE_ATTACHMENT_RECONCILIATION_REQUIRED')}catch{};fail(event,503,'RECONCILIATION_REQUIRED','File tersimpan tetapi belum dapat ditautkan ke tiket.')}
 }
 const responseBody={success:true,data:attachment,meta:meta(event)}
 try{await completeIdempotency(event,claim,201,responseBody)}
 catch{try{await releaseIdempotency(event,claim,false,'FILE_UPLOAD_REPLAY_RECONCILIATION_REQUIRED')}catch{};fail(event,503,'RECONCILIATION_REQUIRED','File tersimpan tetapi status replay belum dapat dipastikan.')}
 setResponseStatus(event,201);setHeader(event,'Location','/api/v1/files/'+attachment.id);setHeader(event,'Cache-Control','private, no-store, max-age=0')
 return responseBody
})
