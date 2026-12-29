-- CA34-INVITATION: CA-04 invite-first lifecycle (create, list, inbox, resend,
-- revoke, reject, expiry materialization, immutability and state truth table).
-- Synthetic fixtures only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(44);

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8102-0000000000c1';
  c2 uuid := '00000000-0000-4000-8102-0000000000c2';
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca34.inv.coach1@example.test');
  PERFORM pg_temp.ca34_user(c2, 'ca34.inv.coach2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8102-0000000000a1', 'ca34.inv.r1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8102-0000000000a2', 'ca34.inv.r2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8102-0000000000a3', 'ca34.inv.r3@example.test');
  PERFORM pg_temp.ca34_customer(c1, 'inv-ok');
  PERFORM pg_temp.ca34_customer(c1, 'inv-norm');
  PERFORM pg_temp.ca34_customer(c1, 'inv-plus1');
  PERFORM pg_temp.ca34_customer(c1, 'inv-plus2');
  PERFORM pg_temp.ca34_customer(c1, 'inv-arch', '{"isArchived":true}'::jsonb);
  PERFORM pg_temp.ca34_customer(c1, 'inv-del', '{"isArchived":false}'::jsonb, true);
  PERFORM pg_temp.ca34_customer(c1, 'inv-noarch', '{}'::jsonb);
  PERFORM pg_temp.ca34_customer(c1, 'inv-strarch', '{"isArchived":"false"}'::jsonb);
  PERFORM pg_temp.ca34_customer(c1, 'inv-reject');
  PERFORM pg_temp.ca34_customer(c1, 'inv-rej-mis');
  PERFORM pg_temp.ca34_customer(c1, 'inv-exp-revoke');
  PERFORM pg_temp.ca34_customer(c1, 'inv-exp-resend');
  PERFORM pg_temp.ca34_customer(c1, 'inv-long');
  PERFORM pg_temp.ca34_customer(c1, 'inv-imm');
  PERFORM pg_temp.ca34_customer(c1, 'inv-imm-term');
  PERFORM pg_temp.ca34_customer(c2, 'inv-c2');
  PERFORM pg_temp.ca34_customer(c2, 'inv-c2-only');
END
$fixtures$;

-- Create ------------------------------------------------------------------------
SELECT pg_temp.ca34_snap('create');
SELECT pg_temp.ca34_create('create', '00000000-0000-4000-8102-0000000000c1', 'inv-ok', 'ca34.inv.r1@example.test', 'inv-k1', 'hello');
SELECT is(pg_temp.ca34_code('create'), 'created', '[INV-001,ID-016] Coach creates a Pending invitation from an owned Customer');
SELECT ok(
  pg_temp.ca34_r('create') ->> 'status' = 'pending'
  AND pg_temp.ca34_r('create') ->> 'delivery_state' = 'queued'
  AND (SELECT bool_and(k IN ('code','invitation_id','status','expires_at','delivery_state'))
       FROM jsonb_object_keys(pg_temp.ca34_r('create')) AS k),
  '[INV-001,AC-INV-03] create returns only id/status/expiry/delivery state; no token, hash, email or Customer');
SELECT is(pg_temp.ca34_delta('create'),
  pg_temp.ca34_expect('{"invitations":1,"invitations_pending":1,"outbox":2,"outbox_with_secret":1,"audit_events":1,"idempotency":1}'),
  '[ID-016,AC-INV-01,CA09-T03] create writes invitation, email and in-app intents, audit and receipt only; no profile, mapping or relationship');
SELECT ok(
  (SELECT i.coach_user_id = '00000000-0000-4000-8102-0000000000c1' AND i.customer_id = 'inv-ok'
          AND i.recipient_email = 'ca34.inv.r1@example.test'
          AND i.recipient_email_normalized = 'ca34.inv.r1@example.test'
          AND i.message = 'hello' AND i.status = 'pending'
          AND i.expires_at = i.created_at + interval '7 days'
          AND (pg_temp.ca34_r('create') ->> 'expires_at')::timestamptz = i.expires_at
   FROM public.coach_athlete_invitations i WHERE i.id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid),
  '[INV-001,AC-INV-01] invitation persists immutable Coach/Customer/recipient context and a seven-day server expiry');
SELECT ok(
  (SELECT octet_length(i.token_hash) = 32
          AND pg_temp.ca34_token_hash(pg_temp.ca34_outbox_token(i.id)) = i.token_hash
          AND (SELECT bool_and(o.payload = jsonb_build_object('invitation_id', i.id)
                               AND position(pg_temp.ca34_outbox_token(i.id) IN o.payload::text) = 0
                               AND position('@' IN o.payload::text) = 0)
               FROM public.notification_outbox o WHERE o.resource_id = i.id)
   FROM public.coach_athlete_invitations i WHERE i.id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid),
  '[AC-INV-03] only a 32-byte SHA-256 is stored; the delivery token exists only as worker-decryptable ciphertext');
SELECT ok(
  (SELECT bool_and(a.metadata = '{"customer_context_present": true}'::jsonb)
   FROM public.coach_athlete_audit_events a
   WHERE a.resource_id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid),
  '[AC-INV-03,ID-034] invitation audit metadata contains no email, token or Customer identifier');

-- Normalization -----------------------------------------------------------------
SELECT pg_temp.ca34_create('norm', '00000000-0000-4000-8102-0000000000c1', 'inv-norm', '  Mixed.Case@Example.TEST ', 'inv-k-norm');
SELECT ok(
  pg_temp.ca34_code('norm') = 'created'
  AND (SELECT recipient_email = '  Mixed.Case@Example.TEST ' AND recipient_email_normalized = 'mixed.case@example.test'
       FROM public.coach_athlete_invitations WHERE customer_id = 'inv-norm'),
  '[INV-014] recipient is stored as given and normalized exactly as lower(btrim(email))');
SELECT pg_temp.ca34_create('plus1', '00000000-0000-4000-8102-0000000000c1', 'inv-plus1', 'ca34.inv+tag@example.test', 'inv-k-plus1');
SELECT pg_temp.ca34_create('plus2', '00000000-0000-4000-8102-0000000000c1', 'inv-plus2', 'ca34.inv@example.test', 'inv-k-plus2');
SELECT ok(
  pg_temp.ca34_code('plus1') = 'created' AND pg_temp.ca34_code('plus2') = 'created'
  AND (SELECT count(DISTINCT recipient_email_normalized) = 2 FROM public.coach_athlete_invitations
       WHERE customer_id IN ('inv-plus1', 'inv-plus2') AND status = 'pending'),
  '[INV-015] plus-tag aliases are not folded into the same correlation key');

-- One Pending invitation per Coach/Customer (ID-025, INV-009) ---------------------
SELECT pg_temp.ca34_snap('dup');
SELECT pg_temp.ca34_create('dup-same', '00000000-0000-4000-8102-0000000000c1', 'inv-ok', ' CA34.INV.R1@example.test', 'inv-k2');
SELECT ok(
  pg_temp.ca34_code('dup-same') = 'existing_pending'
  AND pg_temp.ca34_r('dup-same') ->> 'invitation_id' = pg_temp.ca34_r('create') ->> 'invitation_id',
  '[ID-025,INV-009] same-recipient retry for the Coach/Customer returns the canonical Pending invitation');
SELECT is(pg_temp.ca34_delta('dup'), pg_temp.ca34_expect('{"idempotency":1}'),
  '[ID-025,INV-009] same-recipient retry writes only its idempotency receipt');
SELECT pg_temp.ca34_snap('dup2');
SELECT pg_temp.ca34_create('dup-other', '00000000-0000-4000-8102-0000000000c1', 'inv-ok', 'ca34.inv.r2@example.test', 'inv-k3');
SELECT is(pg_temp.ca34_code('dup-other'), 'invitation_unavailable',
  '[ID-025,INV-009] a different recipient cannot replace the existing Pending invitation');
SELECT ok(
  pg_temp.ca34_delta('dup2') = pg_temp.ca34_expect('{"idempotency":1}')
  AND (SELECT count(*) = 1 AND bool_and(recipient_email = 'ca34.inv.r1@example.test')
       FROM public.coach_athlete_invitations WHERE customer_id = 'inv-ok' AND status = 'pending'),
  '[ID-025,INV-009] recipient and token of the existing invitation are unchanged; still one Pending');

-- Customer eligibility (fail closed) ------------------------------------------------
SELECT pg_temp.ca34_snap('cust');
SELECT pg_temp.ca34_create('arch', '00000000-0000-4000-8102-0000000000c1', 'inv-arch', 'ca34.inv.r2@example.test', 'inv-k-arch');
SELECT pg_temp.ca34_create('del', '00000000-0000-4000-8102-0000000000c1', 'inv-del', 'ca34.inv.r2@example.test', 'inv-k-del');
SELECT pg_temp.ca34_create('other', '00000000-0000-4000-8102-0000000000c1', 'inv-c2-only', 'ca34.inv.r2@example.test', 'inv-k-other');
SELECT pg_temp.ca34_create('noarch', '00000000-0000-4000-8102-0000000000c1', 'inv-noarch', 'ca34.inv.r2@example.test', 'inv-k-noarch');
SELECT pg_temp.ca34_create('strarch', '00000000-0000-4000-8102-0000000000c1', 'inv-strarch', 'ca34.inv.r2@example.test', 'inv-k-strarch');
SELECT pg_temp.ca34_create('missing', '00000000-0000-4000-8102-0000000000c1', 'inv-does-not-exist', 'ca34.inv.r2@example.test', 'inv-k-missing');
SELECT is(pg_temp.ca34_code('arch'), 'customer_unavailable', '[AC-CUST-01,D-03] archived Customer cannot receive an invitation');
SELECT is(pg_temp.ca34_code('del'), 'customer_unavailable', '[ID-006] soft-deleted Customer cannot receive an invitation');
SELECT is(pg_temp.ca34_code('other'), 'customer_unavailable', '[ID-005,SEC-002] another Coach''s Customer is rejected generically');
SELECT ok(
  pg_temp.ca34_code('noarch') = 'customer_unavailable' AND pg_temp.ca34_code('strarch') = 'customer_unavailable'
  AND pg_temp.ca34_code('missing') = 'customer_unavailable',
  '[D-03,RTI-06] missing, non-boolean or absent archive state fails closed');
SELECT is(pg_temp.ca34_delta('cust'), pg_temp.ca34_expect('{"idempotency":6}'),
  '[AC-CUST-01,ID-005,ID-006] ineligible Customers produce no invitation, outbox, audit or identity write (receipt only)');

-- Input validation and authentication --------------------------------------------
SELECT pg_temp.ca34_snap('input');
SELECT pg_temp.ca34_create('bad-email', '00000000-0000-4000-8102-0000000000c1', 'inv-long', 'not-an-email', 'inv-k-bad');
SELECT pg_temp.ca34_create('long-msg', '00000000-0000-4000-8102-0000000000c1', 'inv-long', 'ca34.inv.r2@example.test', 'inv-k-long', repeat('x', 4001));
SELECT pg_temp.ca34_create('no-sub', NULL, 'inv-long', 'ca34.inv.r2@example.test', 'inv-k-nosub');
SELECT ok(
  pg_temp.ca34_code('bad-email') = 'invalid_input' AND pg_temp.ca34_code('long-msg') = 'invalid_input',
  '[INV-001] malformed recipient and over-long message are rejected as invalid_input');
SELECT is(pg_temp.ca34_code('no-sub'), 'unauthenticated', '[SEC-004] authenticated role without an Auth subject is rejected');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8102-0000000000c1',
          $$SELECT public.create_coach_athlete_invitation('inv-long', 'ca34.inv.r2@example.test', NULL, 'inv-k-anon')$$, 'anon')
          ->> 'sqlstate', '42501', '[SEC-001] anon cannot execute create_coach_athlete_invitation');
SELECT is(pg_temp.ca34_delta('input'), pg_temp.ca34_expect(),
  '[SEC-001,SEC-004] rejected input/unauthenticated/anon calls write nothing');

-- Competing invitations from different Coaches coexist (INV-007) ------------------
SELECT pg_temp.ca34_create('c2', '00000000-0000-4000-8102-0000000000c2', 'inv-c2', 'ca34.inv.r1@example.test', 'inv-k-c2');
SELECT ok(
  pg_temp.ca34_code('c2') = 'created'
  AND (SELECT count(*) = 2 FROM public.coach_athlete_invitations
       WHERE recipient_email_normalized = 'ca34.inv.r1@example.test' AND status = 'pending'),
  '[INV-007] two Coaches can hold Pending invitations for the same normalized recipient');

-- Resend preserves recipient, token and expiry (INV-014 resend, AC-INV-02) --------
SELECT pg_temp.ca34_snap('resend');
SELECT pg_temp.ca34_resend('resend', '00000000-0000-4000-8102-0000000000c1',
  (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid, 'inv-k-resend');
SELECT is(pg_temp.ca34_code('resend'), 'delivery_queued', '[AC-INV-02] resend of a Pending invitation queues delivery');
SELECT ok(
  pg_temp.ca34_delta('resend') = pg_temp.ca34_expect('{"outbox":1,"outbox_with_secret":1,"audit_events":1,"idempotency":1}')
  AND (SELECT count(DISTINCT extensions.pgp_sym_decrypt(o.secret_payload_ciphertext,
              (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'coach_athlete_outbox_v1'))) = 1
         AND count(*) = 2
       FROM public.notification_outbox o
       WHERE o.resource_id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid
         AND o.secret_payload_ciphertext IS NOT NULL)
  AND (SELECT expires_at = created_at + interval '7 days' AND status = 'pending'
       FROM public.coach_athlete_invitations WHERE id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid),
  '[AC-INV-02] resend enqueues the same token; recipient, token hash and expiry are unchanged');

-- Revoke ------------------------------------------------------------------------------
INSERT INTO ca34_results (k, r)
SELECT 'inv1-token', to_jsonb(pg_temp.ca34_outbox_token((pg_temp.ca34_r('create') ->> 'invitation_id')::uuid));
SELECT pg_temp.ca34_snap('revoke-other');
SELECT pg_temp.ca34_revoke('revoke-other', '00000000-0000-4000-8102-0000000000c2',
  (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid, 'inv-k-revoke-other');
SELECT ok(
  pg_temp.ca34_code('revoke-other') = 'invitation_unavailable'
  AND pg_temp.ca34_delta('revoke-other') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid) = 'pending',
  '[SEC-002,INV-005] another Coach cannot revoke; invitation and all tables unchanged');
SELECT pg_temp.ca34_snap('revoke');
SELECT pg_temp.ca34_revoke('revoke', '00000000-0000-4000-8102-0000000000c1',
  (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid, 'inv-k-revoke');
SELECT is(pg_temp.ca34_code('revoke'), 'revoked', '[INV-005] inviting Coach revokes a Pending invitation');
SELECT ok(
  pg_temp.ca34_delta('revoke') = pg_temp.ca34_expect('{"invitations_pending":-1,"outbox":1,"outbox_with_secret":-2,"audit_events":1,"idempotency":1}')
  AND (SELECT status = 'revoked' AND revoked_at IS NOT NULL
       FROM public.coach_athlete_invitations WHERE id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid)
  AND (SELECT bool_and(status = 'cancelled' AND secret_payload_ciphertext IS NULL AND secret_key_version IS NULL)
       FROM public.notification_outbox WHERE resource_id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid
         AND template_key <> 'coach_athlete_invitation_revoked')
  AND (SELECT count(*) = 1 AND bool_and(channel = 'in_app' AND status = 'pending' AND secret_payload_ciphertext IS NULL)
       FROM public.notification_outbox WHERE resource_id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid
         AND template_key = 'coach_athlete_invitation_revoked'),
  '[INV-005,AC-INV-03,CA09-T03] revocation is terminal, cancels every earlier intent and stores one in-app revoked event');
SELECT pg_temp.ca34_snap('revoked-accept');
SELECT pg_temp.ca34_accept('revoked-accept', '00000000-0000-4000-8102-0000000000a1',
  (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid, pg_temp.ca34_r('inv1-token') #>> '{}', 'inv-k-revoked-accept');
SELECT ok(
  pg_temp.ca34_code('revoked-accept') = 'invitation_unavailable'
  AND pg_temp.ca34_delta('revoked-accept') = pg_temp.ca34_expect(),
  '[INV-005] the revoked token is immediately unusable and acceptance writes nothing');
SELECT pg_temp.ca34_snap('resend-revoked');
SELECT pg_temp.ca34_resend('resend-revoked', '00000000-0000-4000-8102-0000000000c1',
  (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid, 'inv-k-resend-revoked');
SELECT ok(
  pg_temp.ca34_code('resend-revoked') = 'invitation_unavailable'
  AND pg_temp.ca34_delta('resend-revoked') = pg_temp.ca34_expect('{"audit_events":1,"idempotency":1}')
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid) = 'revoked',
  '[R-70] resend after a terminal state is refused; no delivery intent and no state revival');

-- Reject ------------------------------------------------------------------------------
SELECT pg_temp.ca34_invite('00000000-0000-4000-8102-0000000000c1', 'inv-reject', 'ca34.inv.r3@example.test', 'inv-token-reject');
SELECT pg_temp.ca34_snap('reject');
SELECT pg_temp.ca34_reject('reject', '00000000-0000-4000-8102-0000000000a3',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'inv-reject'), 'inv-k-reject');
SELECT is(pg_temp.ca34_code('reject'), 'rejected', '[INV-006] verified recipient rejects a Pending invitation');
SELECT ok(
  pg_temp.ca34_delta('reject') = pg_temp.ca34_expect('{"invitations_pending":-1,"outbox":1,"outbox_with_secret":-1,"audit_events":1,"idempotency":1}')
  AND (SELECT status = 'rejected' AND responded_at IS NOT NULL
       FROM public.coach_athlete_invitations WHERE customer_id = 'inv-reject')
  AND (SELECT count(*) = 1 FROM public.notification_outbox o
       JOIN public.coach_athlete_invitations i ON i.id = o.resource_id
       WHERE i.customer_id = 'inv-reject' AND o.template_key = 'coach_athlete_invitation_rejected'
         AND o.channel = 'in_app' AND o.status = 'pending'
         AND o.secret_payload_ciphertext IS NULL),
  '[INV-006] rejection is terminal, clears the delivery secret, notifies the Coach and creates no profile/mapping/relationship');
SELECT pg_temp.ca34_invite('00000000-0000-4000-8102-0000000000c1', 'inv-rej-mis', 'ca34.inv.r3@example.test', 'inv-token-rej-mis');
SELECT pg_temp.ca34_snap('reject-mismatch');
SELECT pg_temp.ca34_reject('reject-mismatch', '00000000-0000-4000-8102-0000000000a2',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'inv-rej-mis'), 'inv-k-reject-mis');
SELECT ok(
  pg_temp.ca34_code('reject-mismatch') = 'invitation_unavailable'
  AND pg_temp.ca34_delta('reject-mismatch') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE customer_id = 'inv-rej-mis') = 'pending',
  '[INV-003,SEC-002] a different verified user cannot reject; nothing changes');

-- Expiry materialization -----------------------------------------------------------------
SELECT pg_temp.ca34_invite('00000000-0000-4000-8102-0000000000c1', 'inv-exp-revoke', 'ca34.inv.r2@example.test', 'inv-token-exp1', interval '8 days');
SELECT pg_temp.ca34_snap('exp-revoke');
SELECT pg_temp.ca34_revoke('exp-revoke', '00000000-0000-4000-8102-0000000000c1',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'inv-exp-revoke'), 'inv-k-exp-revoke');
SELECT ok(
  pg_temp.ca34_code('exp-revoke') = 'invitation_expired'
  AND pg_temp.ca34_delta('exp-revoke') = pg_temp.ca34_expect('{"invitations_pending":-1,"outbox":1,"outbox_with_secret":-1,"audit_events":1,"idempotency":1}')
  AND (SELECT status = 'expired' AND expired_at IS NOT NULL FROM public.coach_athlete_invitations WHERE customer_id = 'inv-exp-revoke'),
  '[INV-004,ID-030] revoke after expiry materializes Expired, clears the secret and returns invitation_expired');
SELECT pg_temp.ca34_invite('00000000-0000-4000-8102-0000000000c1', 'inv-exp-resend', 'ca34.inv.r2@example.test', 'inv-token-exp2', interval '8 days');
SELECT pg_temp.ca34_snap('exp-resend');
SELECT pg_temp.ca34_resend('exp-resend', '00000000-0000-4000-8102-0000000000c1',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'inv-exp-resend'), 'inv-k-exp-resend');
SELECT ok(
  pg_temp.ca34_code('exp-resend') = 'invitation_expired'
  AND pg_temp.ca34_delta('exp-resend') = pg_temp.ca34_expect('{"invitations_pending":-1,"outbox":1,"outbox_with_secret":-1,"audit_events":1,"idempotency":1}')
  AND (SELECT status = 'expired' AND expires_at = created_at + interval '7 days'
       FROM public.coach_athlete_invitations WHERE customer_id = 'inv-exp-resend'),
  '[R-70,INV-004] resend after expiry is refused, materializes Expired and never resets expiry');

-- Immutability and state truth table (database backstops) -------------------------------
SELECT pg_temp.ca34_invite('00000000-0000-4000-8102-0000000000c1', 'inv-imm', 'ca34.inv.imm@example.test', 'inv-token-imm');
SELECT pg_temp.ca34_invite('00000000-0000-4000-8102-0000000000c1', 'inv-imm-term', 'ca34.inv.imm@example.test', 'inv-token-imm-term');
UPDATE public.coach_athlete_invitations SET status = 'revoked', revoked_at = now() WHERE customer_id = 'inv-imm-term';
SELECT throws_ok(
  $$UPDATE public.coach_athlete_invitations SET recipient_email = 'ca34.inv.changed@example.test' WHERE customer_id = 'inv-imm'$$,
  '23514', 'invitation_identity_immutable', '[INV-016] recipient email cannot be changed after issue');
SELECT throws_ok(
  $$UPDATE public.coach_athlete_invitations SET token_hash = pg_temp.ca34_token_hash('other') WHERE customer_id = 'inv-imm'$$,
  '23514', 'invitation_identity_immutable', '[INV-016,AC-INV-03] token hash cannot be changed after issue');
SELECT throws_ok(
  $$UPDATE public.coach_athlete_invitations SET customer_id = 'inv-plus1' WHERE customer_id = 'inv-imm'$$,
  '23514', 'invitation_identity_immutable', '[AC-INV-01] Coach/Customer context cannot be changed after issue');
SELECT throws_ok(
  $$UPDATE public.coach_athlete_invitations SET status = 'pending', revoked_at = NULL WHERE customer_id = 'inv-imm-term'$$,
  '23514', 'invitation_terminal_state_immutable', '[Contract 4.1] a terminal invitation can never be reopened');
SELECT throws_ok(
  $$INSERT INTO public.coach_athlete_invitations (coach_user_id, customer_id, recipient_email, token_hash, status)
    VALUES ('00000000-0000-4000-8102-0000000000c1', 'inv-long', 'x@example.test', pg_temp.ca34_token_hash('t-acc'), 'accepted')$$,
  '23514', NULL, '[RTI §4] accepted without responded_at violates the state truth table');
SELECT throws_ok(
  $$INSERT INTO public.coach_athlete_invitations (coach_user_id, customer_id, recipient_email, token_hash, status, invalidated_at, invalidated_reason)
    VALUES ('00000000-0000-4000-8102-0000000000c1', 'inv-long', 'x@example.test', pg_temp.ca34_token_hash('t-inv'), 'invalidated', now(), 'other')$$,
  '23514', NULL, '[RTI §4] invalidation reason must be allowlisted');
SELECT throws_ok(
  $$INSERT INTO public.coach_athlete_invitations (coach_user_id, customer_id, recipient_email, token_hash)
    VALUES ('00000000-0000-4000-8102-0000000000c1', 'inv-imm', 'y@example.test', pg_temp.ca34_token_hash('t-dup'))$$,
  '23505', NULL, '[INV-009,AC-INV-02] database backstop keeps one Pending invitation per Coach/Customer');

-- Read projections (ID-034) ------------------------------------------------------------------
SELECT pg_temp.ca34_coach_list('list-c1', '00000000-0000-4000-8102-0000000000c1');
SELECT pg_temp.ca34_coach_list('list-c2', '00000000-0000-4000-8102-0000000000c2');
SELECT ok(
  jsonb_typeof(pg_temp.ca34_r('list-c2')) = 'array'
  AND jsonb_array_length(pg_temp.ca34_r('list-c2')) = 1
  AND pg_temp.ca34_r('list-c2') -> 0 ->> 'customer_id' = 'inv-c2'
  AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(pg_temp.ca34_r('list-c1')) e WHERE e ->> 'customer_id' LIKE 'inv-c2%'),
  '[ID-034,SEC-002] Coach list returns only the caller''s own invitations');
SELECT ok(
  jsonb_typeof(pg_temp.ca34_r('list-c1')) = 'array'
  AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(pg_temp.ca34_r('list-c1')) e
                  WHERE e ? 'token_hash' OR e ? 'token' OR e ? 'coach_user_id'),
  '[ID-034,AC-INV-03] Coach list exposes no token material');
SELECT pg_temp.ca34_inbox('inbox-r1', '00000000-0000-4000-8102-0000000000a1');
SELECT ok(
  jsonb_typeof(pg_temp.ca34_r('inbox-r1')) = 'array'
  AND jsonb_array_length(pg_temp.ca34_r('inbox-r1')) = 1
  AND pg_temp.ca34_r('inbox-r1') -> 0 ->> 'inviter_label' = 'Coach'
  AND pg_temp.ca34_r('inbox-r1') -> 0 ->> 'invitation_id' = pg_temp.ca34_r('c2') ->> 'invitation_id'
  AND NOT (pg_temp.ca34_r('inbox-r1') -> 0 ?| ARRAY['customer_id','coach_user_id','recipient_email','token_hash']),
  '[ID-034] inbox lists only live Pending invitations for the verified email with a generic inviter label');

SELECT * FROM finish();
ROLLBACK;
