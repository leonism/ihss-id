import { beforeEach, describe, expect, it, vi } from 'vitest'
import { ref } from 'vue'
import { createPageHarness, flush } from './support/page-harness'

const { mount: mountTickets } = createPageHarness('/app/pages/tickets/index.vue')
const { mount: mountTicketDetail } = createPageHarness('/app/pages/tickets/[id].vue')
const { mount: mountDowntime } = createPageHarness('/app/pages/downtime/index.vue')
const ticketId='f1000000-0000-0000-0000-000000000001'
const ticket={id:ticketId,ticket_number:'TK-UAT-001',equipment_id:'a0000000-0000-0000-0000-000000000001',facility_id:'20000000-0000-0000-0000-000000000001',fault_type:'HARDWARE',description:'Device does not power on.',admin_name:'Facility Admin',admin_phone:'081234567890',status:'ON_PROGRESS',follow_up_action:'SERVICE',follow_up_note:'Technician scheduled.',assigned_to:null,sla_deadline:'2026-12-27T00:00:00.000Z',responded_at:'2026-12-26T00:00:00.000Z',resolved_at:null,evidence_object_path:null,ba_penyelesaian_object_path:null,created_at:'2026-12-26T00:00:00.000Z',equipment:{serial_number:'IHSS-UAT-001',product_name:'Pulse Oximeter'},facility:{name:'Puskesmas UAT'},downtime:[]}
const ticketList={data:[ticket],meta:{pagination:{page:1,page_size:25,total:1,total_pages:1}}}

describe('ticket and downtime pages',()=>{
 beforeEach(()=>{document.body.innerHTML=''})

 it('loads the scoped ticket directory and links to ticket detail',async()=>{
  const fetch=vi.fn().mockResolvedValue(ticketList)
  const {root}=mountTickets({session:ref({user:{role_name:'FACILITY_ADMIN'},permissions:['ticket.read']}),fetch})
  await flush()
  expect(fetch).toHaveBeenCalledWith('/api/v1/fault-tickets',{query:{page:1,page_size:25,sort:'-created_at'},retry:0})
  expect(root.textContent).toContain('TK-UAT-001')
  expect(root.querySelector('a[href="/tickets/'+ticketId+'"]')).not.toBeNull()
 })

 it('hides ticket creation when ticket.create is absent',async()=>{
  const fetch=vi.fn().mockResolvedValue(ticketList)
  const {root}=mountTickets({session:ref({user:{role_name:'DINAS_KESEHATAN'},permissions:['ticket.read']}),fetch})
  await flush()
  expect(root.textContent).not.toContain('Create ticket')
  expect(root.textContent).toContain('TK-UAT-001')
 })

 it('does not fetch tickets without ticket.read',async()=>{
  const fetch=vi.fn()
  const {root}=mountTickets({session:ref({user:{role_name:'FIELD_ENGINEER'},permissions:[]}),fetch})
  await flush()
  expect(fetch).not.toHaveBeenCalled()
  expect(root.textContent).toContain('cannot view tickets')
 })

 it('loads ticket detail, messages and registered files',async()=>{
  const fetch=vi.fn()
   .mockResolvedValueOnce({data:ticket})
   .mockResolvedValueOnce({data:[{id:'m1000000-0000-0000-0000-000000000001',sender_id:'a1000000-0000-0000-0000-000000000001',message:'Technician scheduled.',attachment_object_path:null,attachment_file:null,created_at:'2026-12-26T00:10:00.000Z'}]})
   .mockResolvedValueOnce({data:[]})
  const {root}=mountTicketDetail({session:ref({user:{role_name:'PLATFORM_ADMIN'},permissions:['ticket.read','ticket.message','ticket.progress','ticket.resolve']}),fetch,route:ref({params:{id:ticketId}})})
  await flush()
  expect(fetch).toHaveBeenCalledWith('/api/v1/fault-tickets/'+ticketId,{retry:0})
  expect(root.textContent).toContain('TK-UAT-001')
  expect(root.textContent).toContain('Technician scheduled.')
  expect(root.textContent).not.toContain('Start follow-up')
  expect(root.textContent).toContain('Resolve')
 })


 it('shows the progress action only for a pending ticket',async()=>{
  const pending={...ticket,status:'PENDING',follow_up_action:null,follow_up_note:null,responded_at:null}
  const fetch=vi.fn()
   .mockResolvedValueOnce({data:pending})
   .mockResolvedValueOnce({data:[]})
   .mockResolvedValueOnce({data:[]})
  const {root}=mountTicketDetail({session:ref({user:{role_name:'PLATFORM_ADMIN'},permissions:['ticket.read','ticket.progress']}),fetch,route:ref({params:{id:ticketId}})})
  await flush()
  expect(root.textContent).toContain('Start follow-up')
  expect(root.textContent).not.toContain('Resolve')
 })

 it('loads read-only downtime monitoring for an authorized role',async()=>{
  const fetch=vi.fn().mockResolvedValue({data:[{id:'d1000000-0000-0000-0000-000000000001',record_code:'DT-UAT-001',equipment_id:ticket.equipment_id,facility_id:ticket.facility_id,ticket_id:ticketId,status:'ON_PROGRESS',problem_type:'HARDWARE',trigger_type:'MANUAL',resolve_date:null,resolved_hours:null,created_at:'2026-12-26T00:00:00.000Z'}],meta:{pagination:{page:1,page_size:25,total:1,total_pages:1}}})
  const {root}=mountDowntime({session:ref({user:{role_name:'FACILITY_ADMIN'},permissions:['downtime.read']}),fetch})
  await flush()
  expect(fetch).toHaveBeenCalledWith('/api/v1/downtime',{query:{page:1,page_size:25},retry:0})
  expect(root.textContent).toContain('DT-UAT-001')
  expect(root.querySelector('a[href="/downtime/d1000000-0000-0000-0000-000000000001"]')).not.toBeNull()
 })
})
