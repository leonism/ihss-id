<script setup lang="ts">
type ChecklistItem={key:string;label:string;result:'PASS'|'FLAGGED'|'NOT_APPLICABLE';notes?:string}
type FileRow={id:string;file_name:string;mime_type:string;size_bytes:number;can_use_as_proof:boolean}
type Cycle={id:string;counter:number;maintenance_type:string;due_date:string;status:string;actual_date:string|null;notes:string|null;checklist:ChecklistItem[]|null}
type Schedule={id:string;equipment_id:string;facility_id:string;maintenance_type:string;counter:number;due_date:string;status:string;actual_date:string|null;completed_by:string|null;notes:string|null;checklist:ChecklistItem[];equipment:{product_code:string;serial_number:string;product_name:string;status:string;maintenance_counter:number;last_maintenance_at:string|null;category:{category_name:string;maintenance_interval_days:number|null}|null}|null;facility:{name:string;facility_code:string;address:string|null}|null;history:Cycle[];files:FileRow[]}
type CompletionResponse={data:{completed:Cycle;next_schedule:{id:string;counter:number;due_date:string;status:string}}}
const route=useRoute(),id=String(route.params.id)
function todayWibDate(){const p=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Jakarta',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date());const v=Object.fromEntries(p.map(x=>[x.type,x.value]));return v.year+'-'+v.month+'-'+v.day}
const session=useAuthSession(),csrf=useCookie('ihss_csrf')
const canRead=computed(()=>session.value?.permissions.includes('pm.read')===true)
const canComplete=computed(()=>session.value?.permissions.includes('pm.complete')===true)
const schedule=ref<Schedule|null>(null),loading=ref(true),refreshing=ref(false),stale=ref(false),busy=ref(false)
const reusableProofFiles=computed(()=>schedule.value?.files.filter(file=>file.can_use_as_proof)??[])
const error=ref(''),success=ref(''),isOnline=ref(true)
const nextSchedule=ref<{id:string;counter:number;due_date:string}|null>(null)
const actualDate=ref(todayWibDate())
const overallNotes=ref(''),proofFile=ref<File|null>(null),proofFileId=ref('')
const checklist=ref<ChecklistItem[]>([{key:'inspection-1',label:'',result:'PASS'}])
const completionKey=ref(''),uploadKey=ref('')
function addItem(){checklist.value.push({key:crypto.randomUUID(),label:'',result:'PASS'})}
function removeItem(index:number){if(checklist.value.length>1)checklist.value.splice(index,1)}
function selectProof(event:Event){proofFile.value=(event.target as HTMLInputElement).files?.[0]||null;proofFileId.value='';uploadKey.value=''}
async function load(){
 if(!canRead.value)return
 const hadData=!!schedule.value
 loading.value=!hadData;refreshing.value=hadData;error.value=''
 try{
  const r=await $fetch<{data:Schedule}>('/api/v1/maintenance-schedules/'+id,{retry:0})
  schedule.value=r.data;stale.value=false
 }catch{
  error.value=hadData?'Pembaruan gagal. Data terakhir tetap ditampilkan dan mungkin sudah usang.':'Detail PM tidak dapat dimuat. Periksa koneksi atau cakupan akses.'
  stale.value=hadData
 }finally{loading.value=false;refreshing.value=false}
}
async function uploadProof(){
 if(!proofFile.value)return null
 if(!uploadKey.value)uploadKey.value=crypto.randomUUID()
 const form=new FormData();form.append('entity_type','PM');form.append('entity_id',id);form.append('document_type','PM_PROOF');form.append('file',proofFile.value)
 const result=await $fetch<{data:{id:string}}>('/api/v1/files',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':uploadKey.value},body:form,retry:0})
 proofFileId.value=result.data.id
 return proofFileId.value
}
async function completeMaintenance(){
 if(busy.value||!isOnline.value||!schedule.value||schedule.value.status!=='BELUM_SELESAI'||!proofFile.value&&!proofFileId.value)return
 if(checklist.value.some(x=>!x.label.trim()||(x.result==='FLAGGED'&&!(x.notes||'').trim()))){error.value='Lengkapi setiap item checklist dan catatan untuk item yang ditandai.';return}
 if(!completionKey.value)completionKey.value=crypto.randomUUID()
 busy.value=true;error.value='';success.value=''
 try{
  const fileId=proofFileId.value||await uploadProof()
  if(!fileId)throw new Error('Missing PM proof')
  const body={actual_date:actualDate.value,proof_file_id:fileId,checklist:checklist.value.map(x=>({key:x.key,label:x.label.trim(),result:x.result,...(x.notes?.trim()?{notes:x.notes.trim()}:{})})),notes:overallNotes.value.trim()||null}
  const r=await $fetch<CompletionResponse>('/api/v1/maintenance-schedules/'+id+'/completion',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':completionKey.value},body,retry:0})
  nextSchedule.value=r.data.next_schedule
  success.value='Pemeliharaan selesai dan jadwal berikutnya telah dibuat. / Maintenance completed and the next cycle was generated.'
  completionKey.value='';uploadKey.value='';proofFileId.value='';proofFile.value=null
  await load()
 }catch(cause:unknown){
  const apiError=cause as {statusCode?:number;status?:number;data?:{error?:{message?:string};message?:string}}
  const status=Number(apiError.statusCode||apiError.status||0)
  const message=apiError.data?.error?.message||apiError.data?.message
  if(status>=400&&status<500){
   error.value=message||'Permintaan tidak dapat diproses. Periksa data, bukti dan izin Anda. / Request rejected. Check the data, proof and permissions.'
   if(status===409)await load()
  }else{
   const uncertain='Hasil penyelesaian/unggahan belum dapat dipastikan. Muat ulang daftar bukti; jangan unggah ulang dengan kunci baru. / Upload or completion outcome is uncertain. Refresh the proof list; do not re-upload with a new key.'
   await load()
   error.value=uncertain
  }
 }finally{busy.value=false}
}
async function downloadFile(fileId:string){
 try{const r=await $fetch<{data:{download_url:string}}>('/api/v1/files/'+fileId+'/download',{retry:0});window.location.assign(r.data.download_url)}
 catch{error.value='File tidak dapat diunduh. / File could not be downloaded.'}
}
function isOverdue(){return !!schedule.value&&schedule.value.status==='BELUM_SELESAI'&&schedule.value.due_date<todayWibDate()}
watch([actualDate,overallNotes,checklist,proofFileId,proofFile],()=>{if(!busy.value)completionKey.value=''},{deep:true})
watch(canRead,(allowed)=>{if(allowed&&!schedule.value)load()},{immediate:true})
onMounted(()=>{isOnline.value=navigator.onLine;window.addEventListener('online',handleOnline);window.addEventListener('offline',handleOffline)})
onBeforeUnmount(()=>{window.removeEventListener('online',handleOnline);window.removeEventListener('offline',handleOffline)})
function handleOnline(){isOnline.value=true;if(canRead.value)load()}
function handleOffline(){isOnline.value=false}
</script>
<template>
<section class="space-y-6">
 <header class="flex flex-wrap items-start justify-between gap-3"><div><NuxtLink to="/maintenance" class="text-sm underline">← Kembali ke PM / Back to PM</NuxtLink><h1 class="mt-2 text-2xl font-semibold">Siklus Pemeliharaan / Maintenance Cycle</h1><p class="text-sm text-muted-foreground">Pemeriksaan, bukti, hasil, dan siklus berikutnya. / Inspection, evidence, results and next cycle.</p></div><button class="rounded-md border px-3 py-2 text-sm" :disabled="loading||refreshing" @click="load">Muat ulang / Refresh</button></header>
 <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin melihat PM. / You cannot view preventive maintenance.</p>
 <template v-else>
  <p v-if="!isOnline" role="status" class="rounded-lg border p-3 text-sm">Offline. Penyelesaian PM membutuhkan koneksi server aktif; antrean offline belum tersedia sampai kebijakan OD-17 disetujui. / PM completion requires a live server connection; offline queueing is pending OD-17 approval.</p>
  <p v-if="error" role="alert" class="rounded-lg border border-destructive/40 p-3 text-sm">{{error}}</p>
  <p v-if="success" role="status" class="rounded-lg border p-3 text-sm">{{success}} <NuxtLink v-if="nextSchedule" :to="'/maintenance/'+nextSchedule.id" class="underline">Jadwal berikutnya #{{nextSchedule.counter}} · {{nextSchedule.due_date}}</NuxtLink></p>
  <p v-if="stale" class="rounded-lg border p-3 text-sm">Menampilkan data terakhir yang berhasil dimuat. / Showing the last successfully loaded data.</p>
  <div v-if="loading" class="rounded-xl border bg-background p-6 text-sm">Memuat… / Loading…</div>
  <template v-else-if="schedule">
   <div class="grid gap-4 md:grid-cols-2">
    <article class="space-y-2 rounded-xl border bg-background p-4"><div class="flex items-center justify-between"><h2 class="font-semibold">Jadwal / Schedule</h2><span class="rounded-full border px-2 py-1 text-xs">{{schedule.status}}</span></div><p><strong>Jenis:</strong> {{schedule.maintenance_type}}</p><p><strong>Siklus:</strong> #{{schedule.counter}}</p><p><strong>Jatuh tempo:</strong> {{schedule.due_date}} <span v-if="isOverdue()" class="text-destructive">· Terlambat / Overdue</span></p><p v-if="schedule.actual_date"><strong>Tanggal aktual:</strong> {{schedule.actual_date}}</p><p v-if="schedule.completed_by"><strong>Diselesaikan oleh:</strong> {{schedule.completed_by}}</p><p v-if="schedule.notes"><strong>Catatan:</strong> {{schedule.notes}}</p></article>
    <article class="space-y-2 rounded-xl border bg-background p-4"><h2 class="font-semibold">Peralatan & fasilitas / Equipment & facility</h2><p><strong>Peralatan:</strong> {{schedule.equipment?.product_name||'—'}}</p><p><strong>Serial:</strong> {{schedule.equipment?.serial_number||'—'}}</p><p><strong>Kode:</strong> {{schedule.equipment?.product_code||'—'}}</p><p><strong>Status aset:</strong> {{schedule.equipment?.status||'—'}}</p><p><strong>Counter:</strong> {{schedule.equipment?.maintenance_counter??'—'}}</p><p><strong>Terakhir dipelihara:</strong> {{schedule.equipment?.last_maintenance_at||'—'}}</p><p><strong>Kategori:</strong> {{schedule.equipment?.category?.category_name||'—'}}</p><p><strong>Fasilitas:</strong> {{schedule.facility?.name||'—'}} ({{schedule.facility?.facility_code||'—'}})</p></article>
   </div>
   <section class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Checklist pemeriksaan / Inspection checklist</h2>
    <p v-if="schedule.status==='SELESAI'" class="text-sm text-muted-foreground">Checklist tersimpan dan tidak dapat diubah. / Saved checklist is immutable.</p>
    <div v-if="schedule.status==='SELESAI'" class="space-y-2"><div v-for="item in schedule.checklist" :key="item.key" class="rounded-lg border p-3 text-sm"><div class="flex items-center justify-between gap-2"><strong>{{item.label}}</strong><span class="rounded-full border px-2 py-0.5 text-xs">{{item.result}}</span></div><p v-if="item.notes" class="mt-1 text-muted-foreground">{{item.notes}}</p></div></div>
    <div v-else-if="canComplete&&schedule.equipment&&(schedule.equipment.status==='ACTIVE'||schedule.equipment.status==='UNDER_MAINTENANCE')" class="space-y-3">
     <p class="text-xs text-muted-foreground">Masukkan item pemeriksaan berdasarkan SOP teknis yang disetujui fasilitas. Sistem tidak mengarang template teknis. / Enter inspection items from the facility-approved technical SOP. The system does not invent technical templates.</p>
     <div v-for="(item,index) in checklist" :key="item.key" class="grid gap-2 rounded-lg border p-3 md:grid-cols-[1fr_170px_1fr_auto]">
      <label class="text-sm">Item / Item<input v-model="item.label" maxlength="250" required class="mt-1 w-full rounded border bg-background p-2" placeholder="Nama pemeriksaan / Inspection item"></label>
      <label class="text-sm">Hasil / Result<select v-model="item.result" class="mt-1 w-full rounded border bg-background p-2"><option value="PASS">PASS</option><option value="FLAGGED">FLAGGED</option><option value="NOT_APPLICABLE">NOT_APPLICABLE</option></select></label>
      <label class="text-sm">Catatan / Notes<input v-model="item.notes" :required="item.result==='FLAGGED'" maxlength="2000" class="mt-1 w-full rounded border bg-background p-2" :placeholder="item.result==='FLAGGED'?'Wajib untuk item ditandai / Required for flagged item':'Opsional / Optional'"></label>
      <button type="button" class="self-end rounded border px-3 py-2 text-sm" :disabled="checklist.length<=1" @click="removeItem(index)">Hapus / Remove</button>
     </div>
     <button type="button" class="rounded border px-3 py-2 text-sm" @click="addItem">Tambah item / Add item</button>
    </div>
   </section>
   <section class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Bukti pemeliharaan / Maintenance proof</h2><label v-if="schedule.status==='BELUM_SELESAI'&&reusableProofFiles.length" class="block text-sm">Gunakan bukti yang sudah terdaftar / Use an existing proof<select data-testid="existing-proof-select" v-model="proofFileId" class="mt-1 block w-full rounded border bg-background p-2" @change="proofFile=null;uploadKey=''"><option value="">Unggah bukti baru / Upload new proof</option><option v-for="file in reusableProofFiles" :key="file.id" :value="file.id">{{file.file_name}}</option></select></label><div v-if="schedule.files.length" class="space-y-2"><div v-for="file in schedule.files" :key="file.id" class="flex items-center justify-between gap-3 text-sm"><span>{{file.file_name}} · {{Math.ceil(file.size_bytes/1024)}} KiB</span><button class="underline" @click="downloadFile(file.id)">Unduh / Download</button></div></div><p v-else class="text-sm text-muted-foreground">Belum ada bukti terdaftar. / No registered proof yet.</p></section>
   <section v-if="canComplete&&schedule.status==='BELUM_SELESAI'&&schedule.equipment&&(schedule.equipment.status==='ACTIVE'||schedule.equipment.status==='UNDER_MAINTENANCE')" class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Selesaikan siklus / Complete cycle</h2><form class="space-y-3" @submit.prevent="completeMaintenance"><label class="block text-sm">Tanggal aktual / Actual date<input v-model="actualDate" type="date" required class="mt-1 block rounded border bg-background p-2"></label><label class="block text-sm">Bukti (PDF/JPEG/PNG, maks. 5 MiB) / Proof<input type="file" accept=".pdf,.jpg,.jpeg,.png" :required="!proofFileId" class="mt-1 block" @change="selectProof"></label><label class="block text-sm">Catatan umum / Overall notes<textarea v-model="overallNotes" maxlength="4000" rows="3" class="mt-1 w-full rounded border bg-background p-2"></textarea></label><button :disabled="busy||!isOnline||(!proofFile&&!proofFileId)" class="rounded-md bg-primary px-4 py-2 text-sm text-primary-foreground">{{busy?'Memproses… / Processing…':'Selesaikan pemeliharaan / Complete maintenance'}}</button></form></section>
   <section class="space-y-3 rounded-xl border bg-background p-4"><h2 class="font-semibold">Riwayat siklus / Cycle history</h2><div v-if="schedule.history.length===0" class="text-sm text-muted-foreground">Belum ada riwayat. / No history yet.</div><ol v-else class="space-y-2"><li v-for="cycle in schedule.history" :key="cycle.id" class="flex flex-wrap items-center justify-between gap-2 rounded-lg border p-3 text-sm"><span><strong>#{{cycle.counter}} · {{cycle.maintenance_type}}</strong><span class="ml-2 text-muted-foreground">{{cycle.actual_date||cycle.due_date}}</span></span><span class="rounded-full border px-2 py-1 text-xs">{{cycle.status}}</span></li></ol></section>
  </template>
 </template>
</section>
</template>
