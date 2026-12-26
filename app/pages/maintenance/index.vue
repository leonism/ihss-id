<script setup lang="ts">
type Schedule={
 id:string;equipment_id:string;facility_id:string;maintenance_type:string;counter:number;due_date:string;status:string;actual_date:string|null
 equipment:{serial_number:string;product_name:string;status:string}|null
 facility:{name:string;facility_code:string}|null
}
type Response={data:Schedule[];meta:{pagination:{page:number;page_size:number;total:number;total_pages:number}}}
function todayWibDate(){const p=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Jakarta',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date());const v=Object.fromEntries(p.map(x=>[x.type,x.value]));return v.year+'-'+v.month+'-'+v.day}
const session=useAuthSession()
const canRead=computed(()=>session.value?.permissions.includes('pm.read')===true)
const rows=ref<Schedule[]>([])
const pageNo=ref(1),totalPages=ref(0),total=ref(0)
const status=ref(''),overdue=ref('')
const loading=ref(false),loaded=ref(false),refreshing=ref(false),stale=ref(false),error=ref(''),isOnline=ref(true)
async function load(force=false){
 if(!canRead.value||(loaded.value&&!force))return
 loading.value=!loaded.value;refreshing.value=loaded.value;error.value=''
 try{
  const r=await $fetch<Response>('/api/v1/maintenance-schedules',{query:{page:pageNo.value,page_size:25,sort:'due_date',...(status.value?{status:status.value}:{}),...(overdue.value?{overdue:overdue.value}:{})},retry:0})
  rows.value=r.data;total.value=r.meta.pagination.total;totalPages.value=r.meta.pagination.total_pages
  loaded.value=true;stale.value=false
 }catch{
  error.value=rows.value.length?'Pembaruan gagal. Data terakhir tetap ditampilkan dan mungkin sudah usang.':'Jadwal PM tidak dapat dimuat. Periksa koneksi atau cakupan akses.'
  stale.value=rows.value.length>0
 }finally{loading.value=false;refreshing.value=false}
}
function applyFilters(){pageNo.value=1;loaded.value=false;load(true)}
function changePage(next:number){if(next<1||next>totalPages.value)return;pageNo.value=next;load(true)}
function isOverdue(row:Schedule){return row.status==='BELUM_SELESAI'&&row.due_date<todayWibDate()}
watch(canRead,(allowed)=>{if(allowed&&!loaded.value)load(true)},{immediate:true})
onMounted(()=>{isOnline.value=navigator.onLine;window.addEventListener('online',handleOnline);window.addEventListener('offline',handleOffline)})
onBeforeUnmount(()=>{window.removeEventListener('online',handleOnline);window.removeEventListener('offline',handleOffline)})
function handleOnline(){isOnline.value=true;if(canRead.value)load(true)}
function handleOffline(){isOnline.value=false}
</script>
<template>
<section class="space-y-6">
 <header class="flex flex-wrap items-start justify-between gap-3">
  <div><h1 class="text-2xl font-semibold">Pemeliharaan Preventif / Preventive Maintenance</h1><p class="text-sm text-muted-foreground">Jadwal, hasil pemeriksaan, bukti, dan riwayat siklus pemeliharaan. / Schedules, inspection results, evidence and maintenance-cycle history.</p></div>
  <button class="rounded-md border px-3 py-2 text-sm" :disabled="loading||refreshing" @click="load(true)">Muat ulang / Refresh</button>
 </header>
 <p v-if="!canRead" role="alert" class="rounded-xl border bg-background p-5">Anda tidak memiliki izin melihat PM. / You cannot view preventive maintenance.</p>
 <template v-else>
  <p v-if="!isOnline" role="status" class="rounded-lg border p-3 text-sm">Anda sedang offline. Data dapat menjadi usang; daftar akan dimuat ulang setelah koneksi pulih. / You are offline. Data may be stale; the list will refresh after reconnecting.</p>
  <p v-if="error" role="alert" class="rounded-lg border border-destructive/40 p-3 text-sm">{{error}}</p>
  <p v-if="stale" class="rounded-lg border p-3 text-sm">Menampilkan data terakhir yang berhasil dimuat. / Showing the last successfully loaded data.</p>
  <section class="flex flex-wrap items-end gap-3 rounded-xl border bg-background p-4">
   <label class="text-sm">Status / Status<select v-model="status" class="mt-1 block rounded-md border bg-background px-3 py-2"><option value="">Semua / All</option><option value="BELUM_SELESAI">BELUM_SELESAI</option><option value="SELESAI">SELESAI</option></select></label>
   <label class="text-sm">Jatuh tempo / Due status<select v-model="overdue" class="mt-1 block rounded-md border bg-background px-3 py-2"><option value="">Semua / All</option><option value="true">Terlambat / Overdue</option><option value="false">Belum terlambat / Not overdue</option></select></label>
   <button class="rounded-md bg-primary px-4 py-2 text-sm text-primary-foreground" @click="applyFilters">Terapkan / Apply</button>
   <span class="ml-auto text-sm text-muted-foreground">{{total}} jadwal / schedules</span>
  </section>
  <div v-if="loading" class="rounded-xl border bg-background p-6 text-sm">Memuat jadwal… / Loading schedules…</div>
  <div v-else-if="rows.length===0" class="rounded-xl border bg-background p-8 text-center"><h2 class="font-semibold">Belum ada jadwal / No schedules</h2><p class="mt-1 text-sm text-muted-foreground">Jadwal dibuat dari siklus pemeliharaan yang terdaftar. / Schedules are generated from registered maintenance cycles.</p></div>
  <div v-else class="overflow-hidden rounded-xl border bg-background">
   <div class="overflow-x-auto"><table class="w-full min-w-[760px] text-left text-sm">
    <thead class="bg-muted/50"><tr><th class="p-3">Peralatan / Equipment</th><th class="p-3">Fasilitas / Facility</th><th class="p-3">Jenis / Type</th><th class="p-3">Jatuh tempo / Due</th><th class="p-3">Status</th><th class="p-3">Siklus / Cycle</th><th class="p-3"></th></tr></thead>
    <tbody><tr v-for="row in rows" :key="row.id" class="border-t">
     <td class="p-3"><strong>{{row.equipment?.product_name||'—'}}</strong><div class="text-xs text-muted-foreground">{{row.equipment?.serial_number||row.equipment_id}}</div></td>
     <td class="p-3">{{row.facility?.name||'—'}}<div class="text-xs text-muted-foreground">{{row.facility?.facility_code||''}}</div></td>
     <td class="p-3">{{row.maintenance_type}}</td>
     <td class="p-3"><span :class="isOverdue(row)?'font-semibold text-destructive':''">{{row.due_date}}</span><span v-if="isOverdue(row)" class="ml-2 rounded-full border border-destructive/40 px-2 py-0.5 text-xs">Terlambat / Overdue</span></td>
     <td class="p-3"><span class="rounded-full border px-2 py-1 text-xs">{{row.status}}</span></td>
     <td class="p-3">#{{row.counter}}</td>
     <td class="p-3"><NuxtLink :to="'/maintenance/'+row.id" class="underline">Detail / Details</NuxtLink></td>
    </tr></tbody>
   </table></div>
   <footer class="flex items-center justify-between border-t p-3 text-sm"><span>Halaman {{pageNo}} / {{totalPages||1}}</span><div class="flex gap-2"><button class="rounded border px-3 py-1" :disabled="pageNo<=1||loading" @click="changePage(pageNo-1)">Sebelumnya</button><button class="rounded border px-3 py-1" :disabled="pageNo>=totalPages||loading" @click="changePage(pageNo+1)">Berikutnya</button></div></footer>
  </div>
 </template>
</section>
</template>
