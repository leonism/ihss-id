BEGIN;
SELECT plan(22);

SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SET LOCAL ROLE authenticated;

SELECT lives_ok($sql$
  SELECT * FROM public.create_fault_ticket(
    'a0000000-0000-0000-0000-000000000002'::uuid,
    '20000000-0000-0000-0000-000000000001'::uuid,
    'HARDWARE',
    'UAT-DOWNTIME-A: device does not power on.',
    'Facility Admin One',
    '081234567890'
  )
$sql$, 'Facility Admin can create a ticket for equipment in their facility');
SELECT lives_ok($sql$
  SELECT * FROM public.create_fault_ticket(
    'a0000000-0000-0000-0000-000000000002'::uuid,
    '20000000-0000-0000-0000-000000000001'::uuid,
    'OTHER',
    'UAT-DOWNTIME-B: another issue requires evidence.',
    'Facility Admin One',
    '081234567890'
  )
$sql$, 'Facility Admin can create an OTHER ticket for the same equipment');

SELECT throws_ok($sql$
  SELECT * FROM public.progress_fault_ticket(
    (SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%'),
    'SERVICE','Evidence has not been attached.',NULL
  )
$sql$, '42501', NULL, 'Facility Admin cannot progress a ticket');

RESET ROLE;
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000001','evidence',
    'TICKET/'||id::text||'/evidence.pdf','EVIDENCE__uat__evidence.pdf','application/pdf',1024,'TICKET',id
  FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%'
$sql$, 'Evidence metadata is registered for the OTHER ticket');

SET LOCAL ROLE authenticated;
SELECT lives_ok($sql$
  SELECT * FROM public.attach_ticket_evidence(
    (SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%'),
    'TICKET/'||(SELECT id::text FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%')||'/evidence.pdf'
  )
$sql$, 'Facility Admin can attach registered ticket evidence');
SELECT lives_ok($sql$
  SELECT * FROM public.post_ticket_message(
    (SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-A:%'),
    'Technician has been informed and is preparing a visit.',
    NULL
  )
$sql$, 'Facility Admin can post a scoped ticket message');

SELECT throws_ok($sql$
  INSERT INTO public.fault_tickets(equipment_id,facility_id,fault_type,description,admin_name,admin_phone)
  VALUES('a0000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',
    'HARDWARE','Direct write must fail.','Facility Admin','081234567890')
$sql$, '42501', NULL, 'Authenticated users cannot bypass guarded ticket creation');
SELECT ok(NOT has_table_privilege('authenticated','public.ticket_messages','INSERT'),
  'Authenticated users cannot bypass the guarded ticket-message RPC');

RESET ROLE;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL ROLE authenticated;

SELECT lives_ok($sql$
  SELECT * FROM public.progress_fault_ticket(
    (SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-A:%'),
    'SERVICE','Service visit arranged.',NULL
  )
$sql$, 'Platform Admin can progress the first ticket');
SELECT lives_ok($sql$
  SELECT * FROM public.progress_fault_ticket(
    (SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%'),
    'RETURN','Replacement review arranged.',NULL
  )
$sql$, 'Platform Admin can progress the second ticket after evidence is attached');
SELECT is((SELECT count(*)::integer FROM public.downtime_records
  WHERE equipment_id='a0000000-0000-0000-0000-000000000002' AND status='ON_PROGRESS'),
  1, 'Multiple open tickets create only one active downtime record');

RESET ROLE;
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000005','service-reports',
    'TICKET/'||id::text||'/ba.pdf','BA_PENYELESAIAN__uat-a__ba.pdf','application/pdf',1024,'TICKET',id
  FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-A:%'
$sql$, 'First ticket BA evidence metadata is registered');
SELECT lives_ok($sql$
  INSERT INTO public.file_attachments(uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id)
  SELECT 'a1000000-0000-0000-0000-000000000005','service-reports',
    'TICKET/'||id::text||'/ba.pdf','BA_PENYELESAIAN__uat-b__ba.pdf','application/pdf',1024,'TICKET',id
  FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%'
$sql$, 'Second ticket BA evidence metadata is registered');

SET LOCAL ROLE authenticated;
SELECT lives_ok($sql$
  SELECT * FROM public.resolve_fault_ticket(
    (SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-A:%'),
    'TICKET/'||(SELECT id::text FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-A:%')||'/ba.pdf',
    'First issue resolved.'
  )
$sql$, 'Platform Admin can resolve the first ticket with registered BA evidence');
SELECT is((SELECT status FROM public.downtime_records
  WHERE equipment_id='a0000000-0000-0000-0000-000000000002'),
  'ON_PROGRESS'::public.downtime_status, 'Downtime remains open while another ticket is unresolved');
SELECT is((SELECT status FROM public.equipment WHERE id='a0000000-0000-0000-0000-000000000002'::uuid),
  'DOWNTIME'::public.equipment_status, 'Equipment remains in DOWNTIME while another ticket is unresolved');
SELECT ok(EXISTS (
  SELECT 1 FROM public.equipment_status_history h
  WHERE h.equipment_id='a0000000-0000-0000-0000-000000000002'::uuid
    AND h.to_status='DOWNTIME'::public.equipment_status
    AND h.reference_type='TICKET'
    AND h.reference_id=(SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-A:%')
), 'Equipment downtime history references the ticket that opened the shared outage');

SELECT lives_ok($sql$
  SELECT * FROM public.resolve_fault_ticket(
    (SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%'),
    'TICKET/'||(SELECT id::text FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%')||'/ba.pdf',
    'Second issue resolved.'
  )
$sql$, 'Platform Admin can resolve the final ticket with registered BA evidence');
SELECT diag('ticket states after final resolution: '||COALESCE((SELECT string_agg(description||'='||status::text, '; ' ORDER BY description) FROM public.fault_tickets WHERE equipment_id='a0000000-0000-0000-0000-000000000002'),'none'));
SELECT diag('unresolved ticket count: '||(SELECT count(*)::text FROM public.fault_tickets WHERE equipment_id='a0000000-0000-0000-0000-000000000002' AND status IN ('PENDING','ON_PROGRESS')));
SELECT is((SELECT status FROM public.downtime_records
  WHERE equipment_id='a0000000-0000-0000-0000-000000000002'),
  'RESOLVED'::public.downtime_status, 'Downtime closes only after every ticket is resolved');
SELECT is((SELECT status FROM public.equipment WHERE id='a0000000-0000-0000-0000-000000000002'::uuid),
  'ACTIVE'::public.equipment_status, 'Equipment returns to ACTIVE after the final ticket is resolved');
SELECT ok(EXISTS (
  SELECT 1 FROM public.equipment_status_history h
  WHERE h.equipment_id='a0000000-0000-0000-0000-000000000002'::uuid
    AND h.to_status='ACTIVE'::public.equipment_status
    AND h.reference_type='TICKET'
    AND h.reference_id=(SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-B:%')
), 'Equipment reactivation history references the final resolved ticket');
SELECT is((SELECT count(*)::integer FROM public.ticket_messages
  WHERE ticket_id=(SELECT id FROM public.fault_tickets WHERE description LIKE 'UAT-DOWNTIME-A:%')),
  1, 'Ticket message is stored with the authenticated sender');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
