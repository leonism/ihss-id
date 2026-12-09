BEGIN;

SELECT plan(29);

CREATE TEMP TABLE idempotency_test_results (
  name text PRIMARY KEY,
  result jsonb NOT NULL
);
GRANT SELECT, INSERT, UPDATE, DELETE ON idempotency_test_results TO service_role;

SET LOCAL ROLE service_role;

SELECT ok(
  NOT has_function_privilege('anon', 'public.claim_api_idempotency_key(uuid,text,text,text,integer)', 'EXECUTE'),
  'anon cannot execute idempotency claim RPC'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'public.claim_api_idempotency_key(uuid,text,text,text,integer)', 'EXECUTE'),
  'authenticated cannot execute idempotency claim RPC'
);
SELECT ok(
  NOT has_table_privilege('anon', 'private.api_idempotency_records', 'SELECT'),
  'anon cannot read private idempotency records'
);
SELECT ok(
  NOT has_table_privilege('authenticated', 'private.api_idempotency_records', 'SELECT'),
  'authenticated cannot read private idempotency records'
);
SELECT ok(
  has_table_privilege('service_role', 'private.api_idempotency_records', 'SELECT'),
  'service_role can access the private idempotency store'
);

SELECT throws_ok(
  $sql$INSERT INTO private.api_idempotency_records
    (actor_user_id, operation_key, idempotency_key, request_hash, state, claim_token, lease_expires_at, expires_at)
    VALUES
    ('a1111111-1111-4111-8111-111111111111', 'users.create.v1', 'partial-claim-01',
     repeat('f',64), 'RETRYABLE', '33333333-3333-4333-8333-333333333333',
     pg_catalog.clock_timestamp() + interval '60 seconds', pg_catalog.clock_timestamp() + interval '24 hours')$sql$,
  '23514',
  'new row for relation "api_idempotency_records" violates check constraint "api_idempotency_claim_state_consistent"',
  'non-IN_PROGRESS row cannot retain a claim token or lease'
);

SELECT throws_ok(
  $sql$INSERT INTO private.api_idempotency_records
    (actor_user_id, operation_key, idempotency_key, request_hash, state, response_status, response_body, expires_at)
    VALUES
    ('a1111111-1111-4111-8111-111111111111', 'users.create.v1', 'partial-response-01',
     repeat('e',64), 'RETRYABLE', 201, '{"id":"wrong-state"}'::jsonb, pg_catalog.clock_timestamp() + interval '24 hours')$sql$,
  '23514',
  'new row for relation "api_idempotency_records" violates check constraint "api_idempotency_response_state_consistent"',
  'non-COMPLETED row cannot retain a response body or response status'
);

SELECT throws_ok(
  $sql$SELECT public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    repeat('k', 65),
    repeat('a', 64)
  )$sql$,
  '22023',
  'IDEMPOTENCY_KEY_INVALID',
  'database rejects idempotency keys longer than the API contract'
);

SELECT throws_ok(
  $sql$SELECT public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'short-1',
    repeat('a', 64)
  )$sql$,
  '22023',
  'IDEMPOTENCY_KEY_INVALID',
  'database rejects idempotency keys shorter than the API contract'
);

INSERT INTO idempotency_test_results(name, result)
VALUES (
  'primary',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0001',
    repeat('a', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'primary'),
  'CLAIMED',
  'first request atomically claims a new idempotency key'
);
SELECT ok(
  (
    SELECT (result->>'expires_at')::timestamptz > pg_catalog.clock_timestamp() + interval '23 hours'
      AND (result->>'expires_at')::timestamptz <= pg_catalog.clock_timestamp() + interval '24 hours'
    FROM idempotency_test_results WHERE name = 'primary'
  ),
  'new key retention window is 24 hours'
);

SELECT lives_ok(
  $sql$
    SELECT public.complete_api_idempotency_key(
      (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'primary'),
      (SELECT (result->>'claim_token')::uuid FROM idempotency_test_results WHERE name = 'primary'),
      201,
      '{"id":"resource-0001","state":"created"}'::jsonb
    )
  $sql$,
  'claim owner can store a successful response'
);

INSERT INTO idempotency_test_results(name, result)
VALUES (
  'replay',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0001',
    repeat('a', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'replay'),
  'REPLAY',
  'same actor, operation, key and request hash replay a completed response'
);
SELECT is(
  (SELECT (result->>'response_status')::integer FROM idempotency_test_results WHERE name = 'replay'),
  201,
  'replay preserves original HTTP status'
);
SELECT is(
  (SELECT result->'response_body' FROM idempotency_test_results WHERE name = 'replay'),
  '{"id":"resource-0001","state":"created"}'::jsonb,
  'replay preserves the exact stored JSON response'
);

INSERT INTO idempotency_test_results(name, result)
VALUES (
  'conflict',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0001',
    repeat('b', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'conflict'),
  'CONFLICT',
  'same key with a different request hash returns conflict'
);

INSERT INTO idempotency_test_results(name, result)
VALUES (
  'active',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0002',
    repeat('c', 64)
  )
);
INSERT INTO idempotency_test_results(name, result)
VALUES (
  'active_duplicate',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0002',
    repeat('c', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'active_duplicate'),
  'IN_PROGRESS',
  'concurrent duplicate sees an active claim instead of executing twice'
);

SELECT throws_ok(
  $sql$
    SELECT public.complete_api_idempotency_key(
      (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'active'),
      'b2222222-2222-4222-8222-222222222222',
      201,
      '{"id":"should-not-complete"}'::jsonb
    )
  $sql$,
  '42501',
  'IDEMPOTENCY_CLAIM_NOT_OWNED',
  'a different claim token cannot complete another reservation'
);

SELECT lives_ok(
  $sql$
    SELECT public.release_api_idempotency_key(
      (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'active'),
      (SELECT (result->>'claim_token')::uuid FROM idempotency_test_results WHERE name = 'active'),
      true,
      'PRE_SIDE_EFFECT_FAILURE'
    )
  $sql$,
  'known no-side-effect failure can release a claim as retryable'
);
INSERT INTO idempotency_test_results(name, result)
VALUES (
  'safe_retry',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0002',
    repeat('c', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'safe_retry'),
  'CLAIMED',
  'explicitly retryable reservation can be claimed again'
);
SELECT ok(
  (SELECT result->>'claim_token' FROM idempotency_test_results WHERE name = 'safe_retry')
  IS DISTINCT FROM
  (SELECT result->>'claim_token' FROM idempotency_test_results WHERE name = 'active'),
  'safe retry receives a fresh fencing token'
);

SELECT lives_ok(
  $sql$
    SELECT public.release_api_idempotency_key(
      (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'safe_retry'),
      (SELECT (result->>'claim_token')::uuid FROM idempotency_test_results WHERE name = 'safe_retry'),
      false,
      'EXTERNAL_SIDE_EFFECT_UNKNOWN'
    )
  $sql$,
  'uncertain side effect releases into reconciliation rather than retry'
);
INSERT INTO idempotency_test_results(name, result)
VALUES (
  'unsafe_retry',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0002',
    repeat('c', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'unsafe_retry'),
  'RECONCILIATION_REQUIRED',
  'uncertain operation is not automatically retried'
);

INSERT INTO idempotency_test_results(name, result)
VALUES (
  'lease',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0003',
    repeat('d', 64)
  )
);
UPDATE private.api_idempotency_records
   SET lease_expires_at = pg_catalog.clock_timestamp() - interval '1 second'
 WHERE id = (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'lease');
INSERT INTO idempotency_test_results(name, result)
VALUES (
  'expired_lease',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0003',
    repeat('d', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'expired_lease'),
  'RECONCILIATION_REQUIRED',
  'expired in-progress lease is quarantined instead of automatically reclaimed'
);

UPDATE private.api_idempotency_records
   SET expires_at = pg_catalog.clock_timestamp() - interval '1 second'
 WHERE id = (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'primary');
INSERT INTO idempotency_test_results(name, result)
VALUES (
  'expired_key_reuse',
  public.claim_api_idempotency_key(
    'a1111111-1111-4111-8111-111111111111',
    'users.create.v1',
    'request-key-0001',
    repeat('e', 64)
  )
);
SELECT is(
  (SELECT result->>'status' FROM idempotency_test_results WHERE name = 'expired_key_reuse'),
  'CLAIMED',
  'expired completed key can be reused for a new request'
);

SELECT lives_ok(
  $sql$
    SELECT public.complete_api_idempotency_key(
      (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'expired_key_reuse'),
      (SELECT (result->>'claim_token')::uuid FROM idempotency_test_results WHERE name = 'expired_key_reuse'),
      201,
      '{"id":"resource-0002"}'::jsonb
    )
  $sql$,
  'reused key can complete the new operation'
);

UPDATE private.api_idempotency_records
   SET expires_at = pg_catalog.clock_timestamp() - interval '1 second'
 WHERE id = (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'expired_key_reuse');
SELECT is(
  public.purge_expired_api_idempotency_keys(100),
  1,
  'bounded cleanup removes only the expired completed row'
);
SELECT is(
  (SELECT pg_catalog.count(*)::integer FROM private.api_idempotency_records
    WHERE id = (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'expired_key_reuse')),
  0,
  'expired completed record was purged'
);
UPDATE private.api_idempotency_records
   SET expires_at = pg_catalog.clock_timestamp() - interval '1 second'
 WHERE id = (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'unsafe_retry');
SELECT is(
  (SELECT state FROM private.api_idempotency_records
    WHERE id = (SELECT (result->>'record_id')::uuid FROM idempotency_test_results WHERE name = 'unsafe_retry')),
  'RECONCILIATION_REQUIRED',
  'cleanup and recovery rules preserve uncertain operations for manual reconciliation'
);

ROLLBACK;
