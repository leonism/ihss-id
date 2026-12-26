BEGIN;
SELECT plan(37);

SELECT ok(NOT has_table_privilege('authenticated','public.notifications','INSERT'),
  'authenticated cannot insert notification rows directly');
SELECT ok(NOT has_table_privilege('authenticated','public.notifications','DELETE'),
  'authenticated cannot delete notification rows directly');
SELECT ok(has_table_privilege('authenticated','public.notifications','UPDATE'),
  'authenticated may update only its read state');
SELECT ok(NOT has_function_privilege('authenticated','private.emit_notification(text,uuid,public.notif_type,text,text,uuid,text)','EXECUTE'),
  'authenticated cannot call the internal notification emitter');
SELECT ok(NOT has_function_privilege('anon','private.emit_notification(text,uuid,public.notif_type,text,text,uuid,text)','EXECUTE'),
  'anonymous callers cannot call the internal notification emitter');

SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_notification_read_guard' AND NOT tgisinternal),
  'notification update guard is installed');
SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_notify_ticket_created' AND NOT tgisinternal),
  'ticket creation fan-out trigger is installed');
SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_notify_ticket_responded' AND NOT tgisinternal),
  'ticket response fan-out trigger is installed');
SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_notify_ticket_resolved' AND NOT tgisinternal),
  'ticket resolution fan-out trigger is installed');
SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_notify_delivery_arrived' AND NOT tgisinternal),
  'delivery receipt fan-out trigger is installed');
SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_notify_handover_completed' AND NOT tgisinternal),
  'handover completion fan-out trigger is installed');
SELECT ok(EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_notify_pm_completed' AND NOT tgisinternal),
  'PM completion fan-out trigger is installed');
SELECT ok(EXISTS (SELECT 1 FROM pg_enum e JOIN pg_type t ON t.oid=e.enumtypid
  WHERE t.typname='notif_type' AND e.enumlabel='PM_COMPLETED'),
  'PM completion has its own notification type');

SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000001'
    AND type='TICKET_CREATED' AND reference_id='b0000000-0000-0000-0000-000000000001'),
  'ticket creation notifies the owning Facility Admin');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000005'
    AND type='TICKET_CREATED' AND reference_id='b0000000-0000-0000-0000-000000000001'),
  'ticket creation notifies Platform Admin');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000002'
    AND type='TICKET_RESPONDED' AND reference_id='b0000000-0000-0000-0000-000000000003'),
  'ticket progress notifies the destination Facility Admin');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000002'
    AND type='TICKET_RESOLVED' AND reference_id='b0000000-0000-0000-0000-000000000003'),
  'ticket resolution notifies the destination Facility Admin');

SELECT ok(EXISTS (SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='notifications'
    AND policyname='notifications_read' AND cmd='SELECT'),
  'notification reads remain protected by own-row RLS');
SELECT ok(EXISTS (SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='notifications'
    AND policyname='notifications_mark_read' AND cmd='UPDATE'),
  'notification updates remain protected by own-row RLS');

SELECT private.emit_notification(
  'test.read-guard','a1000000-0000-0000-0000-000000000001',
  'TICKET_CREATED'::public.notif_type,'Test read guard','Read guard test',NULL,NULL
);
SELECT private.emit_notification(
  'test.immutable','a1000000-0000-0000-0000-000000000001',
  'TICKET_CREATED'::public.notif_type,'Test immutable','Immutable test',NULL,NULL
);
SELECT private.emit_notification(
  'test.other-user','a1000000-0000-0000-0000-000000000002',
  'TICKET_CREATED'::public.notif_type,'Other user','Other user test',NULL,NULL
);
SELECT private.emit_notification(
  'test.dedupe','a1000000-0000-0000-0000-000000000001',
  'TICKET_CREATED'::public.notif_type,'Dedupe test','Dedupe test',NULL,NULL
);
SELECT private.emit_notification(
  'test.dedupe','a1000000-0000-0000-0000-000000000001',
  'TICKET_CREATED'::public.notif_type,'Dedupe test','Dedupe test',NULL,NULL
);
SELECT is((SELECT count(*)::integer FROM public.notifications
  WHERE dedupe_key='notify:test.dedupe:a1000000-0000-0000-0000-000000000001'),
  1,'replayed event keys create only one notification');

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';

SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000001'
    AND type='TICKET_CREATED' AND reference_id='b0000000-0000-0000-0000-000000000001'),
  'a user can read their own ticket notification');
SELECT is((SELECT count(*)::integer FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000002'),
  0,'a user cannot read another user notification');
SELECT lives_ok($sql$
  UPDATE public.notifications SET is_read=true
  WHERE dedupe_key='notify:test.other-user:a1000000-0000-0000-0000-000000000002'
$sql$,'cross-user update is filtered by RLS without exposing row existence');
SELECT lives_ok($sql$
  UPDATE public.notifications SET is_read=true
  WHERE dedupe_key='notify:test.read-guard:a1000000-0000-0000-0000-000000000001'
$sql$,'a user can mark their own notification read');
SELECT ok((SELECT is_read FROM public.notifications
  WHERE dedupe_key='notify:test.read-guard:a1000000-0000-0000-0000-000000000001'),
  'the own notification read state is persisted');
SELECT lives_ok($sql$
  UPDATE public.notifications SET is_read=true
  WHERE dedupe_key='notify:test.read-guard:a1000000-0000-0000-0000-000000000001'
$sql$,'repeated mark-read is idempotent');
SELECT throws_ok($sql$
  UPDATE public.notifications SET is_read=false
  WHERE dedupe_key='notify:test.read-guard:a1000000-0000-0000-0000-000000000001'
$sql$,'23514','NOTIFICATION_READ_IS_ONE_WAY',
  'a read notification cannot be marked unread');
SELECT throws_ok($sql$
  UPDATE public.notifications SET title='Tampered',is_read=true
  WHERE dedupe_key='notify:test.immutable:a1000000-0000-0000-0000-000000000001'
$sql$,'23514','NOTIFICATION_IMMUTABLE_FIELDS',
  'notification content cannot be changed while marking it read');

RESET ROLE;
SELECT ok(NOT (SELECT is_read FROM public.notifications
  WHERE dedupe_key='notify:test.other-user:a1000000-0000-0000-0000-000000000002'),
  'cross-user update did not change the other user notification');

-- Registered private objects used to exercise delivery, handover and PM event
-- notifications through their real guarded RPCs.
INSERT INTO storage.objects (id,bucket_id,name,owner,owner_id,metadata)
VALUES
  ('b3000000-0000-0000-0000-000000000001','distribution-receipts',
   'DISTRIBUTION/d0000000-0000-0000-0000-000000000003/receipt.pdf',
   '90000000-0000-0000-0000-000000000001','90000000-0000-0000-0000-000000000001',
   '{"mimetype":"application/pdf","size":2048}'::jsonb),
  ('b3000000-0000-0000-0000-000000000002','pm-proofs',
   'PM/c0000000-0000-0000-0000-000000000001/pm-proof.pdf',
   '90000000-0000-0000-0000-000000000001','90000000-0000-0000-0000-000000000001',
   '{"mimetype":"application/pdf","size":2048}'::jsonb),
  ('b3000000-0000-0000-0000-000000000003','handover-docs',
   'HANDOVER/f1000000-0000-0000-0000-000000000002/STTB__receipt.pdf',
   '90000000-0000-0000-0000-000000000005','90000000-0000-0000-0000-000000000005',
   '{"mimetype":"application/pdf","size":2048}'::jsonb),
  ('b3000000-0000-0000-0000-000000000004','handover-docs',
   'HANDOVER/f1000000-0000-0000-0000-000000000002/BASTO__receipt.pdf',
   '90000000-0000-0000-0000-000000000005','90000000-0000-0000-0000-000000000005',
   '{"mimetype":"application/pdf","size":2048}'::jsonb),
  ('b3000000-0000-0000-0000-000000000005','handover-docs',
   'HANDOVER/f1000000-0000-0000-0000-000000000002/BA_ASPAK__receipt.pdf',
   '90000000-0000-0000-0000-000000000005','90000000-0000-0000-0000-000000000005',
   '{"mimetype":"application/pdf","size":2048}'::jsonb);

SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
INSERT INTO public.file_attachments (
  id,uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id,checksum_sha256
) VALUES
  ('ab000000-0000-0000-0000-000000000001','a1000000-0000-0000-0000-000000000001',
   'distribution-receipts','DISTRIBUTION/d0000000-0000-0000-0000-000000000003/receipt.pdf',
   'receipt.pdf','application/pdf',2048,'DISTRIBUTION','d0000000-0000-0000-0000-000000000003',repeat('a',64)),
  ('ab000000-0000-0000-0000-000000000002','a1000000-0000-0000-0000-000000000001',
   'pm-proofs','PM/c0000000-0000-0000-0000-000000000001/pm-proof.pdf',
   'pm-proof.pdf','application/pdf',2048,'PM','c0000000-0000-0000-0000-000000000001',repeat('b',64));

RESET ROLE;
SET LOCAL request.jwt.claim.sub = '';
SET LOCAL request.jwt.claim.role = '';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';
INSERT INTO public.file_attachments (
  id,uploaded_by,bucket,object_path,file_name,mime_type,size_bytes,entity_type,entity_id,checksum_sha256
) VALUES
  ('ab000000-0000-0000-0000-000000000003','a1000000-0000-0000-0000-000000000005',
   'handover-docs','HANDOVER/f1000000-0000-0000-0000-000000000002/STTB__receipt.pdf',
   'STTB__receipt.pdf','application/pdf',2048,'HANDOVER','f1000000-0000-0000-0000-000000000002',repeat('c',64)),
  ('ab000000-0000-0000-0000-000000000004','a1000000-0000-0000-0000-000000000005',
   'handover-docs','HANDOVER/f1000000-0000-0000-0000-000000000002/BASTO__receipt.pdf',
   'BASTO__receipt.pdf','application/pdf',2048,'HANDOVER','f1000000-0000-0000-0000-000000000002',repeat('d',64)),
  ('ab000000-0000-0000-0000-000000000005','a1000000-0000-0000-0000-000000000005',
   'handover-docs','HANDOVER/f1000000-0000-0000-0000-000000000002/BA_ASPAK__receipt.pdf',
   'BA_ASPAK__receipt.pdf','application/pdf',2048,'HANDOVER','f1000000-0000-0000-0000-000000000002',repeat('e',64));

RESET ROLE;
SET LOCAL request.jwt.claim.sub = '';
SET LOCAL request.jwt.claim.role = '';
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000001';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT lives_ok($sql$
  SELECT * FROM public.confirm_distribution_receipt(
    'd0000000-0000-0000-0000-000000000003',
    CURRENT_DATE,
    'Receiver UAT',
    'Kepala Puskesmas',
    '081200000001',
    NULL,
    NULL,
    'ab000000-0000-0000-0000-000000000001',
    NULL
  )
$sql$,'receipt confirmation emits a delivery event through the guarded RPC');
SELECT lives_ok($sql$
  SELECT public.complete_maintenance_schedule(
    'c0000000-0000-0000-0000-000000000001',
    CURRENT_DATE,
    'ab000000-0000-0000-0000-000000000002',
    '[{"key":"visual","label":"Visual inspection","result":"PASS"}]'::jsonb,
    NULL
  )
$sql$,'PM completion emits an event through the guarded RPC');

RESET ROLE;
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claim.sub = '90000000-0000-0000-0000-000000000005';
SET LOCAL request.jwt.claim.role = 'authenticated';
SELECT lives_ok($sql$
  SELECT * FROM public.complete_handover(
    'f1000000-0000-0000-0000-000000000002',
    'HANDOVER/f1000000-0000-0000-0000-000000000002/STTB__receipt.pdf',
    'HANDOVER/f1000000-0000-0000-0000-000000000002/BASTO__receipt.pdf',
    'HANDOVER/f1000000-0000-0000-0000-000000000002/BA_ASPAK__receipt.pdf'
  )
$sql$,'handover completion emits an event through the guarded RPC');

RESET ROLE;

SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000001'
    AND type='DELIVERY_ARRIVED' AND reference_id='d0000000-0000-0000-0000-000000000003'),
  'delivery receipt notifies the destination Facility Admin');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000007'
    AND type='HANDOVER_COMPLETE' AND reference_id='f1000000-0000-0000-0000-000000000002'),
  'handover completion notifies the matching Dinas jurisdiction');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000005'
    AND type='HANDOVER_COMPLETE' AND reference_id='f1000000-0000-0000-0000-000000000002'),
  'handover completion notifies Platform Admin');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000001'
    AND type='PM_COMPLETED' AND reference_id='c0000000-0000-0000-0000-000000000001'),
  'PM completion notifies the owning Facility Admin');
SELECT ok(EXISTS (SELECT 1 FROM public.notifications
  WHERE user_id='a1000000-0000-0000-0000-000000000005'
    AND type='PM_COMPLETED' AND reference_id='c0000000-0000-0000-0000-000000000001'),
  'PM completion notifies Platform Admin');

SELECT * FROM finish();
ROLLBACK;
