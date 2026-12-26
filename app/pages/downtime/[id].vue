<script setup lang="ts">
type Detail={id:string;record_code:string;equipment_id:string;facility_id:string;ticket_id:string;status:string;problem_type:string;follow_up_action:string|null;follow_up_note:string|null;trigger_type:string;resolve_date:string|null;resolved_hours:number|null;created_at:string;equipment:{serial_number:string;product_name:string;status:string}|null;ticket:{ticket_number:string;status:string;fault_type:string;description:string}|null}
const session=useAuthSession(),canRead=computed(()=>session.value?.permissions.includes('downtime.read')===true),id=String(useRoute().params.id)
const row=ref<Detail|null>(null),loading=ref(true),error=ref('')
async function load(){if(!canRead.value)return;loading.value=true;error.value='';try{const r=await $fetch<{data:Detail}>('/api/v1/downtime/'+id,{retry:0});row.value=r.data}catch{error.value='Detail downtime tidak dapat dimuat. / Downtime detail could not be loaded.'}finally{loading.value=false}}
onMounted(load)
</script>
<template>
<section class="space-y-5">
 <header><NuxtLink to="/downtime" class="text-sm underline">← Kembali / Back</NuxtLink><h1 class="mt-2 text-2xl font-semibold">{{row?.record_code||'Detail downtime'}}</h1><p class="text-sm text-muted-foreground">Catatan hanya-baca dari alur tiket. / Read-only record from ticket workflow.</p></header>
 <p v-if="!canRead" role="alert" class="rounded-xl border p-5">Anda tidak memiliki izin. / You are not authorized.</p>
 <p v-else-if="loading" class="rounded-xl border p-5 text-sm">Memuat… / Loading…</p>
 <p v-else-if="error" role="alert" class="rounded-xl border border-destructive/40 p-4 text-sm">{{error}}</p>
 <template v-else-if="row">
  <div class="grid gap-4 md:grid-cols-2">
   <article class="space-y-2 rounded-xl border bg-background p-4"><h2 class="font-semibold">Downtime</h2><p><strong>Status:</strong> {{row.status}}</p><p><strong>Problem:</strong> {{row.problem_type}}</p><p><strong>Trigger:</strong> {{row.trigger_type}}</p><p><strong>Mulai:</strong> {{new Date(row.created_at).toLocaleString()}}</p><p><strong>Selesai:</strong> {{row.resolve_date||'—'}}</p><p><strong>Durasi:</strong> {{row.resolved_hours??'Masih berlangsung'}}</p><p v-if="row.follow_up_note"><strong>Catatan:</strong> {{row.follow_up_note}}</p></article>
   <article class="space-y-2 rounded-xl border bg-background p-4"><h2 class="font-semibold">Peralatan</h2><p>{{row.equipment?.serial_number}} · {{row.equipment?.product_name}}</p><p>Status aset: {{row.equipment?.status}}</p><h2 class="mt-4 font-semibold">Tiket terkait</h2><NuxtLink v-if="row.ticket" :to="'/tickets/'+row.ticket_id" class="underline">{{row.ticket.ticket_number}}</NuxtLink><p v-if="row.ticket">{{row.ticket.status}} · {{row.ticket.fault_type}}</p><p v-if="row.ticket">{{row.ticket.description}}</p></article>
  </div>
 </template>
</section>
</template>
