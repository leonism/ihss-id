<script setup lang="ts">
type Equipment={id:string;serial_number:string;product_name:string;facility_id:string|null;status:string;facility:{name:string;facility_code:string}|null}
type Ticket={id:string;ticket_number:string;equipment_id:string;facility_id:string;fault_type:string;description:string;status:string;sla_deadline:string;created_at:string;assigned_to:string|null}
type TicketResponse={data:Ticket[];meta:{pagination:{page:number;page_size:number;total:number;total_pages:number}}}
const session=useAuthSession()
const canRead=computed(()=>session.value?.permissions.includes('ticket.read')===true)
const canCreate=computed(()=>session.value?.permissions.includes('ticket.create')===true)
const rows=ref<Ticket[]>([]),equipment=ref<Equipment[]>([])
const pageNo=ref(1),totalPages=ref(0),total=ref(0),status=ref(''),search=ref('')
const loading=ref(false),loaded=ref(false),refreshing=ref(false),error=ref('')
const equipmentId=ref(''),faultType=ref('HARDWARE'),description=ref(''),adminName=ref(''),adminPhone=ref(''),evidence=ref<File|null>(null)
const busy=ref(false),createKey=ref(''),uploadKey=ref(''),pendingTicketId=ref('')
const csrf=useCookie('ihss_csrf')
const statuses=['PENDING','ON_PROGRESS','SELESAI']
async function loadEquipment(){
 if(!canCreate.value)return
 try{const r=await $fetch<{data:Equipment[]}>('/api/v1/equipment',{query:{page:1,page_size:100,sort:'-created_at'},retry:0});equipment.value=r.data.filter(x=>x.facility_id&&x.status!=='DECOMMISSIONED')}
 catch{equipment.value=[]}
}
async function load(force=false){
 if(!canRead.value||(loaded.value&&!force))return
 loading.value=!loaded.value;refreshing.value=loaded.value;error.value=''
 try{
  const r=await $fetch<TicketResponse>('/api/v1/fault-tickets',{query:{page:pageNo.value,page_size:25,sort:'-created_at',...(status.value?{status:status.value}:{}),...(search.value.trim()?{q:search.value.trim()}:{})},retry:0})
  rows.value=r.data;total.value=r.meta.pagination.total;totalPages.value=r.meta.pagination.total_pages;loaded.value=true
 }catch{error.value='Tiket tidak dapat dimuat. Periksa koneksi atau izin Anda.'}
 finally{loading.value=false;refreshing.value=false}
}
async function createTicket(){
 if(busy.value||!equipmentId.value)return
 const selected=equipment.value.find(x=>x.id===equipmentId.value)
 if(!selected?.facility_id)return
 if(faultType.value==='OTHER'&&!evidence.value){error.value='Bukti wajib untuk jenis gangguan OTHER.';return}
 if(!createKey.value)createKey.value=crypto.randomUUID()
 busy.value=true;error.value=''
 try{
  let id=pendingTicketId.value
  if(!id){
   const r=await $fetch<{data:Ticket}>('/api/v1/fault-tickets',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':createKey.value},body:{equipment_id:selected.id,facility_id:selected.facility_id,fault_type:faultType.value,description:description.value,admin_name:adminName.value,admin_phone:adminPhone.value},retry:0})
   id=r.data.id;pendingTicketId.value=id
  }
  if(evidence.value){
   if(!uploadKey.value)uploadKey.value=crypto.randomUUID()
   const form=new FormData();form.append('entity_type','TICKET');form.append('entity_id',id);form.append('document_type','TICKET_EVIDENCE');form.append('file',evidence.value)
   await $fetch('/api/v1/files',{method:'POST',headers:{'x-csrf-token':csrf.value||'','Idempotency-Key':uploadKey.value},body:form,retry:0})
  }
  createKey.value='';uploadKey.value='';pendingTicketId.value='';equipmentId.value='';faultType.value='HARDWARE';description.value='';adminName.value='';adminPhone.value='';evidence.value=null
  pageNo.value=1;loaded.value=false;await load(true)
 }catch(e){error.value='Tiket dibuat atau diunggah sebagian. Gunakan kembali aksi yang sama untuk melanjutkan, jangan membuat tiket baru.'}
 finally{busy.value=false}
}
function selectEvidence(e:Event){const target=e.target as HTMLInputElement;evidence.value=target.files?.[0]||null}
function searchTickets(){pageNo.value=1;loaded.value=false;load(true)}
function changePage(n:number){if(n<1||n>totalPages.value)return;pageNo.value=n;load(true)}
onMounted(()=>{load();loadEquipment()})
</script>
<template>
<section class="space-y-6">
 <header class="flex flex-wrap items-start justify-between gap-3"><div><h1 class="text-2xl font-semibold">Laporan Kendala / Fault Tickets</h1><p class="text-sm text-muted-foreground">Pelaporan, tindak lanjut, dan riwayat gangguan peralatan. / Equipment fault reports and follow-up.</p></div><button class="rounded-md border px-3 py-2 text-sm" :disabled="loading||refreshing" @click="load(true)">Muat ulang / Refresh</button></header>
 <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin melihat tiket. / You cannot view tickets.</p>
 <template v-else>
  <form v-if="canCreate" class="space-y-3 rounded-xl border bg-background p-4" @submit.prevent="createTicket">
   <h2 class="font-semibold">Buat laporan / Create ticket</h2>
   <div class="grid gap-3 md:grid-cols-2">
    <label class="text-sm">Peralatan / Equipment<select v-model="equipmentId" required class="mt-1 w-full rounded border bg-background p-2"><option value="" disabled>Pilih peralatan</option><option v-for="item in equipment" :key="item.id" :value="item.id">{{item.serial_number}} · {{item.product_name}} · {{item.facility?.name}}</option></select></label>
    <label class="text-sm">Jenis gangguan / Fault type<select v-model="faultType" class="mt-1 w-full rounded border bg-background p-2"><option>HARDWARE</option><option>SOFTWARE</option><option>POWER_BATTERY</option><option>OTHER</option></select></label>
    <label class="text-sm">Nama pelapor / Reporter name<input v-model="adminName" required maxlength="200" class="mt-1 w-full rounded border p-2"></label>
    <label class="text-sm">Nomor telepon / Phone<input v-model="adminPhone" required maxlength="24" class="mt-1 w-full rounded border p-2"></label>
   </div>
   <label class="block text-sm">Deskripsi / Description<textarea v-model="description" required minlength="10" maxlength="2000" rows="3" class="mt-1 w-full rounded border p-2"></textarea></label>
   <label class="block text-sm">Bukti awal (PDF/JPEG/PNG, maks. 5 MiB) / Initial evidence<input type="file" accept=".pdf,.jpg,.jpeg,.png" class="mt-1 block" @change="selectEvidence"></label>
   <p v-if="faultType==='OTHER'" class="text-xs text-amber-700">Bukti wajib diunggah sebelum tiket dapat diproses. / Evidence is required before this ticket can be progressed.</p>
   <button :disabled="busy||!equipmentId" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground disabled:opacity-50">{{busy?'Menyimpan…':'Buat tiket / Create ticket'}}</button>
  </form>
  <form class="grid gap-3 sm:grid-cols-[1fr_220px_auto]" @submit.prevent="searchTickets">
   <input v-model="search" placeholder="Cari nomor tiket / Search ticket number" class="rounded border bg-background p-2 text-sm">
   <select v-model="status" class="rounded border bg-background p-2 text-sm"><option value="">Semua status / All statuses</option><option v-for="s in statuses" :key="s" :value="s">{{s}}</option></select>
   <button class="rounded-md border px-4 py-2 text-sm">Filter</button>
  </form>
  <p v-if="error" role="alert" class="rounded-lg border border-destructive/40 p-3 text-sm">{{error}}</p>
  <p v-if="refreshing" class="text-xs text-muted-foreground">Memperbarui… / Refreshing…</p>
  <div v-if="loading" class="rounded-xl border bg-background p-6 text-sm">Memuat tiket… / Loading tickets…</div>
  <div v-else-if="rows.length===0" class="rounded-xl border bg-background p-6 text-sm">Belum ada tiket pada filter ini. / No tickets match these filters.</div>
  <div v-else class="overflow-x-auto rounded-xl border bg-background">
   <table class="w-full text-sm"><thead class="bg-muted/50 text-left"><tr><th class="p-3">Tiket</th><th class="p-3">Jenis</th><th class="p-3">Status</th><th class="p-3">Batas SLA</th><th class="p-3">Dibuat</th></tr></thead><tbody><tr v-for="row in rows" :key="row.id" class="border-t"><td class="p-3"><NuxtLink :to="'/tickets/'+row.id" class="font-medium underline">{{row.ticket_number}}</NuxtLink><p class="max-w-sm truncate text-xs text-muted-foreground">{{row.description}}</p></td><td class="p-3">{{row.fault_type}}</td><td class="p-3">{{row.status}}</td><td class="p-3">{{new Date(row.sla_deadline).toLocaleString()}}</td><td class="p-3">{{new Date(row.created_at).toLocaleDateString()}}</td></tr></tbody></table>
  </div>
  <footer class="flex items-center justify-between text-sm"><span>{{total}} tiket / tickets</span><div class="flex gap-2"><button class="rounded border px-3 py-1" :disabled="pageNo<=1" @click="changePage(pageNo-1)">Sebelumnya</button><span class="py-1">{{pageNo}} / {{Math.max(totalPages,1)}}</span><button class="rounded border px-3 py-1" :disabled="pageNo>=totalPages" @click="changePage(pageNo+1)">Berikutnya</button></div></footer>
 </template>
</section>
</template>
