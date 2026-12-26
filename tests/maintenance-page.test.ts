import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { clickText, createPageHarness, flush } from './support/page-harness'

const { mount: mountList } = createPageHarness('/app/pages/maintenance/index.vue')
const { mount: mountDetail } = createPageHarness('/app/pages/maintenance/[id].vue')
const scheduleId='c0000000-0000-0000-0000-000000000005'
const schedule={
 id:scheduleId,equipment_id:'a0000000-0000-0000-0000-000000000005',facility_id:'20000000-0000-0000-0000-000000000001',
 maintenance_type:'Kalibrasi',counter:1,due_date:'2026-12-20',status:'BELUM_SELESAI',actual_date:null,
 proof_doc_object_path:null,completed_by:null,notes:null,checklist:[],
 equipment:{product_code:'MON-005',serial_number:'MON-UAT-005',product_name:'Patient Monitor',status:'UNDER_MAINTENANCE',maintenance_counter:0,last_maintenance_at:null,category:{category_name:'Monitoring',maintenance_interval_days:180}},
 facility:{name:'Puskesmas Bandung 1',facility_code:'PSKMS-UAT-001',address:'Jl. Uji 1'},
 history:[{id:scheduleId,counter:1,maintenance_type:'Kalibrasi',due_date:'2026-12-20',status:'BELUM_SELESAI',actual_date:null,notes:null,checklist:[]}],
 files:[],
}
const listResponse={
 data:[{id:scheduleId,equipment_id:schedule.equipment_id,facility_id:schedule.facility_id,maintenance_type:'Kalibrasi',counter:1,due_date:'2026-12-20',status:'BELUM_SELESAI',equipment:{serial_number:'MON-UAT-005',product_name:'Patient Monitor',status:'UNDER_MAINTENANCE'},facility:{name:'Puskesmas Bandung 1',facility_code:'PSKMS-UAT-001'}}],
 meta:{pagination:{page:1,page_size:25,total:1,total_pages:1}},
}

describe('preventive maintenance pages',()=>{
 beforeEach(()=>{document.body.innerHTML=''})

 it('loads a scoped PM directory and links to cycle detail',async()=>{
  const fetch=vi.fn().mockResolvedValue(listResponse)
  const {root}=mountList({session:ref({user:{role_name:'FIELD_ENGINEER'},permissions:['pm.read','pm.complete']}),fetch})
  await flush()
  expect(fetch).toHaveBeenCalledWith('/api/v1/maintenance-schedules',{query:{page:1,page_size:25,sort:'due_date'},retry:0})
  expect(root.textContent).toContain('MON-UAT-005')
  expect(root.textContent).toContain('Puskesmas Bandung 1')
  expect(root.querySelector('a[href="/maintenance/'+scheduleId+'"]')).not.toBeNull()
 })

 it('preserves the last successful PM list and marks it stale after refresh failure',async()=>{
  const fetch=vi.fn().mockResolvedValueOnce(listResponse).mockRejectedValueOnce({statusCode:503})
  const {root}=mountList({session:ref({user:{role_name:'FIELD_ENGINEER'},permissions:['pm.read']}),fetch})
  await flush()
  await clickText(root,'Refresh')
  expect(root.textContent).toContain('MON-UAT-005')
  expect(root.textContent).toContain('Data terakhir tetap ditampilkan')
 })

 it('does not fetch PM data without pm.read',async()=>{
  const fetch=vi.fn()
  const {root}=mountList({session:ref({user:{role_name:'FACILITY_ADMIN'},permissions:[]}),fetch})
  await flush()
  expect(fetch).not.toHaveBeenCalled()
  expect(root.textContent).toContain('tidak memiliki izin melihat PM')
 })

 it('loads a cycle detail and exposes completion only to pm.complete users',async()=>{
  const fetch=vi.fn().mockResolvedValue({data:schedule})
  const {root}=mountDetail({
   session:ref({user:{role_name:'FIELD_ENGINEER'},permissions:['pm.read','pm.complete']}),
   fetch,route:ref({params:{id:scheduleId}}),
  })
  await flush()
  expect(fetch).toHaveBeenCalledWith('/api/v1/maintenance-schedules/'+scheduleId,{retry:0})
  expect(root.textContent).toContain('Patient Monitor')
  expect(root.textContent).toContain('UNDER_MAINTENANCE')
  expect(root.textContent).toContain('Selesaikan siklus / Complete cycle')
  expect(root.textContent).toContain('Tambah item / Add item')
 })

 it('keeps PM detail read-only when the user lacks pm.complete',async()=>{
  const fetch=vi.fn().mockResolvedValue({data:schedule})
  const {root}=mountDetail({
   session:ref({user:{role_name:'DINAS_KESEHATAN'},permissions:['pm.read']}),
   fetch,route:ref({params:{id:scheduleId}}),
  })
  await flush()
  expect(root.textContent).toContain('Patient Monitor')
  expect(root.textContent).not.toContain('Selesaikan siklus / Complete cycle')
 })

 it('shows offline state and disables online-only PM completion',async()=>{
  const fetch=vi.fn().mockResolvedValue({data:schedule})
  const {root}=mountDetail({
   session:ref({user:{role_name:'FIELD_ENGINEER'},permissions:['pm.read','pm.complete']}),
   fetch,route:ref({params:{id:scheduleId}}),
  })
  await flush()
  window.dispatchEvent(new Event('offline'))
  await flush()
  expect(root.textContent).toContain('antrean offline belum tersedia')
  const button=[...root.querySelectorAll('button')].find(x=>x.textContent?.includes('Complete maintenance'))
  expect(button?.disabled).toBe(true)
 })

 it('offers previously uploaded proof only when the caller owns it',async()=>{
  const withProof={...schedule,files:[
   {id:'b2000000-0000-0000-0000-000000000001',file_name:'pm-proof.pdf',mime_type:'application/pdf',size_bytes:2048,can_use_as_proof:true},
   {id:'b2000000-0000-0000-0000-000000000002',file_name:'other-user.pdf',mime_type:'application/pdf',size_bytes:2048,can_use_as_proof:false},
  ]}
  const fetch=vi.fn().mockResolvedValue({data:withProof})
  const {root}=mountDetail({
   session:ref({user:{role_name:'FIELD_ENGINEER'},permissions:['pm.read','pm.complete']}),
   fetch,route:ref({params:{id:scheduleId}}),
  })
  await flush()
  expect(root.textContent).toContain('Use an existing proof')
  expect(root.textContent).toContain('pm-proof.pdf')
  const proofSelect=root.querySelector('[data-testid="existing-proof-select"]')
  const options=[...proofSelect!.querySelectorAll('option')].map(option=>option.textContent||'')
  expect(options.some(option=>option.includes('pm-proof.pdf'))).toBe(true)
  expect(options.some(option=>option.includes('other-user.pdf'))).toBe(false)
 })
})
