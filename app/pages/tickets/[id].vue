<script setup lang="ts">
type Ticket={id:string;ticket_number:string;equipment_id:string;facility_id:string;fault_type:string;description:string;admin_name:string;admin_phone:string;status:string;follow_up_action:string|null;follow_up_note:string|null;assigned_to:string|null;sla_deadline:string;responded_at:string|null;resolved_at:string|null;evidence_object_path:string|null;ba_penyelesaian_object_path:string|null;created_at:string;equipment:{serial_number:string;product_name:string;status:string}|null;facility:{name:string;facility_code:string;address:string|null}|null;downtime:unknown[]}
type Message={id:string;sender_id:string;message:string;attachment_object_path:string|null;attachment_file:{id:string;file_name:string}|null;created_at:string}
type FileRow={id:string;file_name:string;mime_type:string;size_bytes:number;object_path:string;bucket:string}
const route=useRoute(),id=String(route.params.id)
const session=useAuthSession(),csrf=useCookie('ihss_csrf')
const canRead=computed(()=>session.value?.permissions.includes('ticket.read')===true)
const canMessage=computed(()=>session.value?.permissions.includes('ticket.message')===true)
const canProgress=computed(()=>session.value?.permissions.includes('ticket.progress')===true)
const canResolve=computed(()=>session.value?.permissions.includes('ticket.resolve')===true)
const ticket=ref<Ticket|null>(null),messages=ref<Message[]>([]),files=ref<FileRow[]>([])
const loading=ref(true),busy=ref(false),error=ref('')
const messageText=ref(''),messageFile=ref<File|null>(null),messageKey=ref(''),messageUploadKey=ref('')
const followUpAction=ref('SERVICE'),followUpNote=ref(''),assignedTo=ref(''),progressKey=ref('')
const baFile=ref<File|null>(null),resolutionNote=ref(''),resolveKey=ref(''),baUploadKey=ref('')
async function load(){
 if(!canRead.value)return
 loading.value=true;error.value=''
 try{
  const [t,m,f]=await Promise.all([
   $fetch<{data:Ticket}>('/api/v1/fault-tickets/'+id,{retry:0}),
   $fetch<{data:Message[]}>('/api/v1/fault-tickets/'+id+'/messages',{retry:0}),
   $fetch<{data:FileRow[]}>('/api/v1/files',{query:{entity_type:'TICKET',entity_id:id},retry:0}),
  ])
  ticket.value=t.data;messages.value=m.data;files.value=f.data
 }catch{error.value='Detail tiket tidak dapat dimuat. Periksa koneksi atau cakupan akses.'}
 finally{loading.value=false}
}
function fileChanged(e:Event,target:'message'|'ba'){const file=(e.target as HTMLInputElement).files?.[0]||null;if(target==='message')messageFile.value=file;else baFile.value=file}
async function uploadFile(file:File,documentType:'TICKET_MESSAGE'|'TICKET_BA_PENYELESAIAN',key:string){
 const form=new FormData();form.append('entity_type','TICKET');form.append('entity_id',id);form.append('document_type',documentType);form.append('file',file)
 return await $fetch<{data:FileRow}>('/api/v1/files',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':key},body:form,retry:0})
}
async function sendMessage(){
 if(busy.value||!messageText.value.trim())return
 if(!messageKey.value)messageKey.value=crypto.randomUUID()
 busy.value=true;error.value=''
 try{
  let attachmentId:string|undefined
  if(messageFile.value){if(!messageUploadKey.value)messageUploadKey.value=crypto.randomUUID();const f=await uploadFile(messageFile.value,'TICKET_MESSAGE',messageUploadKey.value);attachmentId=f.data.id}
  await $fetch('/api/v1/fault-tickets/'+id+'/messages',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':messageKey.value},body:{message:messageText.value.trim(),attachment_file_id:attachmentId},retry:0})
  messageText.value='';messageFile.value=null;messageKey.value='';messageUploadKey.value='';await load()
 }catch{error.value='Pesan atau lampiran belum dapat dipastikan. Gunakan kembali isi dan file yang sama untuk melanjutkan.'}
 finally{busy.value=false}
}
async function progressTicket(){
 if(busy.value)return
 if(!progressKey.value)progressKey.value=crypto.randomUUID()
 busy.value=true;error.value=''
 try{
  await $fetch('/api/v1/fault-tickets/'+id+'/follow-up',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':progressKey.value},body:{follow_up_action:followUpAction.value,follow_up_note:followUpNote.value||null,assigned_to:assignedTo.value||null},retry:0})
  progressKey.value='';await load()
 }catch{error.value='Tindak lanjut belum dapat dipastikan. Muat ulang sebelum mengulangi aksi.'}
 finally{busy.value=false}
}
async function resolveTicket(){
 if(busy.value||!baFile.value)return
 if(!resolveKey.value)resolveKey.value=crypto.randomUUID()
 if(!baUploadKey.value)baUploadKey.value=crypto.randomUUID()
 busy.value=true;error.value=''
 try{
  const f=await uploadFile(baFile.value,'TICKET_BA_PENYELESAIAN',baUploadKey.value)
  await $fetch('/api/v1/fault-tickets/'+id+'/resolve',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':resolveKey.value},body:{ba_penyelesaian_file_id:f.data.id,follow_up_note:resolutionNote.value||null},retry:0})
  resolveKey.value='';baUploadKey.value='';baFile.value=null;await load()
 }catch{error.value='Penyelesaian atau unggahan BA belum dapat dipastikan. Gunakan kembali file dan isi yang sama.'}
 finally{busy.value=false}
}
async function downloadFile(fileId:string){
 try{const r=await $fetch<{data:{download_url:string}}>('/api/v1/files/'+fileId+'/download',{retry:0});window.location.assign(r.data.download_url)}
 catch{error.value='File tidak dapat diunduh.'}
}
onMounted(load)
</script>
<template>
<section class="space-y-6">
 <header class="flex flex-wrap items-start justify-between gap-3"><div><NuxtLink to="/tickets" class="text-sm underline">← Kembali ke tiket / Back to tickets</NuxtLink><h1 class="mt-2 text-2xl font-semibold">{{ticket?.ticket_number||'Detail tiket / Ticket detail'}}</h1><p class="text-sm text-muted-foreground">Rincian gangguan, pesan, dan tindak lanjut. / Fault details, messages and follow-up.</p></div><button class="rounded-md border px-3 py-2 text-sm" @click="load">Muat ulang / Refresh</button></header>
 <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin melihat tiket. / You cannot view this ticket.</p>
 <template v-else>
  <p v-if="error" role="alert" class="rounded-lg border border-destructive/40 p-3 text-sm">{{error}}</p>
  <div v-if="loading" class="rounded-xl border bg-background p-6 text-sm">Memuat… / Loading…</div>
  <template v-else-if="ticket">
   <div class="grid gap-4 md:grid-cols-2">
    <article class="space-y-2 rounded-xl border bg-background p-4"><div class="flex items-center justify-between"><h2 class="font-semibold">Informasi tiket / Ticket information</h2><span class="rounded-full border px-2 py-1 text-xs">{{ticket.status}}</span></div><p><strong>Jenis:</strong> {{ticket.fault_type}}</p><p><strong>Deskripsi:</strong> {{ticket.description}}</p><p><strong>Pelapor:</strong> {{ticket.admin_name}} · {{ticket.admin_phone}}</p><p><strong>SLA:</strong> {{new Date(ticket.sla_deadline).toLocaleString()}}</p><p><strong>Dibuat:</strong> {{new Date(ticket.created_at).toLocaleString()}}</p><p v-if="ticket.follow_up_action"><strong>Tindak lanjut:</strong> {{ticket.follow_up_action}} · {{ticket.follow_up_note}}</p><p v-if="ticket.assigned_to"><strong>Ditugaskan:</strong> {{ticket.assigned_to}}</p></article>
    <article class="space-y-2 rounded-xl border bg-background p-4"><h2 class="font-semibold">Peralatan & fasilitas / Equipment & facility</h2><p><strong>Peralatan:</strong> {{ticket.equipment?.product_name||'—'}}</p><p><strong>Serial:</strong> {{ticket.equipment?.serial_number||'—'}}</p><p><strong>Status aset:</strong> {{ticket.equipment?.status||'—'}}</p><p><strong>Fasilitas:</strong> {{ticket.facility?.name||'—'}} ({{ticket.facility?.facility_code||'—'}})</p><p v-if="ticket.downtime.length"><strong>Downtime:</strong> {{ticket.downtime.length}} record</p></article>
   </div>
   <section class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Dokumen / Evidence files</h2><p v-if="files.length===0" class="text-sm text-muted-foreground">Belum ada dokumen terdaftar. / No registered files.</p><ul class="space-y-2"><li v-for="f in files" :key="f.id" class="flex items-center justify-between gap-3 border-b pb-2 text-sm"><span>{{f.file_name}} <span class="text-xs text-muted-foreground">({{Math.ceil(f.size_bytes/1024)}} KiB)</span></span><button class="underline" @click="downloadFile(f.id)">Unduh / Download</button></li></ul></section>
   <section class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Percakapan / Messages</h2><div v-if="messages.length===0" class="text-sm text-muted-foreground">Belum ada pesan. / No messages yet.</div><ol class="space-y-3"><li v-for="m in messages" :key="m.id" class="rounded-lg bg-muted/40 p-3"><p class="text-xs text-muted-foreground">{{m.sender_id}} · {{new Date(m.created_at).toLocaleString()}}</p><p class="mt-1 whitespace-pre-wrap text-sm">{{m.message}}</p><p v-if="m.attachment_file" class="mt-2 text-xs"><button class="underline" @click="downloadFile(m.attachment_file!.id)">{{m.attachment_file.file_name}}</button></p></li></ol>
    <form v-if="canMessage&&ticket.status!=='SELESAI'" class="space-y-2 border-t pt-3" @submit.prevent="sendMessage"><label class="block text-sm">Pesan / Message<textarea v-model="messageText" required maxlength="4000" rows="3" class="mt-1 w-full rounded border p-2"></textarea></label><label class="block text-sm">Lampiran opsional / Optional attachment<input type="file" accept=".pdf,.jpg,.jpeg,.png" class="mt-1 block" @change="e=>fileChanged(e,'message')"></label><button :disabled="busy" class="rounded-md bg-primary px-4 py-2 text-sm text-primary-foreground">Kirim pesan / Send message</button></form>
   </section>
   <section v-if="canProgress&&ticket.status==='PENDING'" class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Tindak lanjut / Progress ticket</h2><form class="grid gap-3 md:grid-cols-2" @submit.prevent="progressTicket"><label class="text-sm">Tindakan<select v-model="followUpAction" class="mt-1 w-full rounded border p-2"><option>SERVICE</option><option>RETURN</option><option>DISKUSI</option></select></label><label class="text-sm">Assigned user UUID (opsional)<input v-model="assignedTo" class="mt-1 w-full rounded border p-2" placeholder="UUID pengguna aktif"></label><label class="text-sm md:col-span-2">Catatan tindak lanjut<textarea v-model="followUpNote" rows="2" maxlength="2000" class="mt-1 w-full rounded border p-2"></textarea></label><button :disabled="busy" class="rounded-md bg-primary px-4 py-2 text-sm text-primary-foreground">Mulai tindak lanjut / Start follow-up</button></form></section>
   <section v-if="canResolve&&ticket.status==='ON_PROGRESS'" class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Selesaikan tiket / Resolve ticket</h2><form class="space-y-3" @submit.prevent="resolveTicket"><label class="block text-sm">BA Penyelesaian (PDF/JPEG/PNG, maks. 5 MiB)<input type="file" required accept=".pdf,.jpg,.jpeg,.png" class="mt-1 block" @change="e=>fileChanged(e,'ba')"></label><label class="block text-sm">Catatan penyelesaian<textarea v-model="resolutionNote" rows="2" maxlength="2000" class="mt-1 w-full rounded border p-2"></textarea></label><button :disabled="busy||!baFile" class="rounded-md bg-primary px-4 py-2 text-sm text-primary-foreground">Selesaikan / Resolve</button></form></section>
  </template>
 </template>
</section>
</template>
