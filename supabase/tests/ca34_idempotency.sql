-- CA34-IDEMPOTENCY: IDEM-001..004, ID-028, ID-029 across every mutating RPC.
-- Same key + same request returns the same logical outcome without new writes;
-- same key + different request conflicts without side effects. Synthetic fixtures
-- only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(22);

CREATE TEMP TABLE ca34_ids (k text PRIMARY KEY, id uuid NOT NULL) ON COMMIT DROP;
CREATE FUNCTION pg_temp.iid(p_key text) RETURNS uuid LANGUAGE sql AS $$ SELECT id FROM ca34_ids WHERE k = p_key $$;

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8106-0000000000c1';
  c2 uuid := '00000000-0000-4000-8106-0000000000c2';
  p uuid;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca34.idm.coach1@example.test');
  PERFORM pg_temp.ca34_user(c2, 'ca34.idm.coach2@example.test');
  FOREACH p IN ARRAY ARRAY[
    '00000000-0000-4000-8106-0000000000a1', '00000000-0000-4000-8106-0000000000a2',
    '00000000-0000-4000-8106-0000000000a3', '00000000-0000-4000-8106-0000000000a4',
    '00000000-0000-4000-8106-0000000000a5', '00000000-0000-4000-8106-0000000000a6']::uuid[] LOOP
    PERFORM pg_temp.ca34_user(p, 'ca34.idm.' || right(p::text, 2) || '@example.test');
  END LOOP;
  PERFORM pg_temp.ca34_customer(c1, 'idm-create');
  PERFORM pg_temp.ca34_customer(c1, 'idm-create-2');
  PERFORM pg_temp.ca34_customer(c2, 'idm-c2');
  PERFORM pg_temp.ca34_customer(c1, 'idm-resend');
  PERFORM pg_temp.ca34_customer(c1, 'idm-reject');
  PERFORM pg_temp.ca34_customer(c1, 'idm-accept');
  PERFORM pg_temp.ca34_customer(c1, 'idm-block');
  PERFORM pg_temp.ca34_customer(c1, 'idm-expired');
  PERFORM pg_temp.ca34_customer(c1, 'idm-cust-gone');
  PERFORM pg_temp.ca34_customer(c1, 'idm-conflict');
  PERFORM pg_temp.ca34_customer(c2, 'idm-conflict-c2');
  PERFORM pg_temp.ca34_customer(c1, 'idm-map');
  PERFORM pg_temp.ca34_customer(c1, 'idm-incomplete');
  INSERT INTO ca34_ids VALUES ('resend', pg_temp.ca34_invite(c1, 'idm-resend', 'ca34.idm.x@example.test', 'idm-tok-resend'));
  INSERT INTO ca34_ids VALUES ('reject', pg_temp.ca34_invite(c1, 'idm-reject', 'ca34.idm.a2@example.test', 'idm-tok-reject'));
  INSERT INTO ca34_ids VALUES ('accept', pg_temp.ca34_invite(c1, 'idm-accept', 'ca34.idm.a1@example.test', 'idm-tok-accept'));
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8106-0000000000a3');
  INSERT INTO ca34_ids VALUES ('block', pg_temp.ca34_invite(c1, 'idm-block', 'ca34.idm.a3@example.test', 'idm-tok-block'));
  PERFORM pg_temp.ca34_customer(c2, 'idm-block-c2');
  INSERT INTO ca34_ids VALUES ('block_c2', pg_temp.ca34_invite(c2, 'idm-block-c2', 'ca34.idm.a3@example.test', 'idm-tok-block-c2'));
  INSERT INTO ca34_ids VALUES ('expired', pg_temp.ca34_invite(c1, 'idm-expired', 'ca34.idm.a4@example.test', 'idm-tok-expired', interval '8 days'));
  INSERT INTO ca34_ids VALUES ('gone', pg_temp.ca34_invite(c1, 'idm-cust-gone', 'ca34.idm.a5@example.test', 'idm-tok-gone'));
  DELETE FROM public.coach_entities WHERE user_id = c1 AND id = 'idm-cust-gone';
  -- A6: C1's Customer is already mapped to another Athlete (mapping_conflict keeps the invitation Pending).
  PERFORM pg_temp.ca34_mapping(c1, 'idm-conflict', pg_temp.ca34_profile(
    pg_temp.ca34_user('00000000-0000-4000-8106-0000000000b6', 'ca34.idm.b6@example.test')), true);
  INSERT INTO ca34_ids VALUES ('conflict', pg_temp.ca34_invite(c1, 'idm-conflict', 'ca34.idm.a6@example.test', 'idm-tok-conflict'));
  INSERT INTO ca34_ids VALUES ('conflict_c2', pg_temp.ca34_invite(c2, 'idm-conflict-c2', 'ca34.idm.a6@example.test', 'idm-tok-conflict-c2'));
  INSERT INTO ca34_ids VALUES ('map', pg_temp.ca34_mapping(c1, 'idm-map', pg_temp.ca34_profile(
    pg_temp.ca34_user('00000000-0000-4000-8106-0000000000b7', 'ca34.idm.b7@example.test'))));
  INSERT INTO ca34_ids VALUES ('incomplete', pg_temp.ca34_invite(c1, 'idm-incomplete', 'ca34.idm.y@example.test', 'idm-tok-incomplete'));
END
$fixtures$;

-- create -------------------------------------------------------------------------------------
SELECT pg_temp.ca34_create('create', '00000000-0000-4000-8106-0000000000c1', 'idm-create', 'ca34.idm.r@example.test', 'idm-k1');
SELECT pg_temp.ca34_snap('create-replay');
SELECT pg_temp.ca34_create('create-replay', '00000000-0000-4000-8106-0000000000c1', 'idm-create', 'ca34.idm.r@example.test', 'idm-k1');
SELECT ok(
  pg_temp.ca34_code('create') = 'created' AND pg_temp.ca34_code('create-replay') = 'created'
  AND (pg_temp.ca34_r('create-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_r('create-replay') ->> 'invitation_id' = pg_temp.ca34_r('create') ->> 'invitation_id',
  '[IDEM-001,ID-028] create replay returns the same invitation');
SELECT is(pg_temp.ca34_delta('create-replay'), pg_temp.ca34_expect(),
  '[IDEM-001,ID-028] create replay writes no invitation, outbox, audit or receipt');
SELECT pg_temp.ca34_snap('create-conflict');
SELECT pg_temp.ca34_create('create-conflict', '00000000-0000-4000-8106-0000000000c1', 'idm-create-2', 'ca34.idm.r@example.test', 'idm-k1');
SELECT ok(
  pg_temp.ca34_code('create-conflict') = 'idempotency_conflict'
  AND pg_temp.ca34_delta('create-conflict') = pg_temp.ca34_expect(),
  '[IDEM-002,ID-029] same key with a different payload conflicts without side effects');
SELECT pg_temp.ca34_create('create-other-actor', '00000000-0000-4000-8106-0000000000c2', 'idm-c2', 'ca34.idm.r@example.test', 'idm-k1');
SELECT is(pg_temp.ca34_code('create-other-actor'), 'created', '[IDEM scope] the key is scoped per actor');

-- revoke (same key string as create: scoped per operation) ------------------------------------
SELECT pg_temp.ca34_revoke('revoke', '00000000-0000-4000-8106-0000000000c1', (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid, 'idm-k1');
SELECT pg_temp.ca34_snap('revoke-replay');
SELECT pg_temp.ca34_revoke('revoke-replay', '00000000-0000-4000-8106-0000000000c1', (pg_temp.ca34_r('create') ->> 'invitation_id')::uuid, 'idm-k1');
SELECT ok(
  pg_temp.ca34_code('revoke') = 'revoked' AND pg_temp.ca34_code('revoke-replay') = 'revoked'
  AND (pg_temp.ca34_r('revoke-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_delta('revoke-replay') = pg_temp.ca34_expect(),
  '[IDEM-001,IDEM scope] revoke is scoped per operation and its replay writes nothing');
SELECT pg_temp.ca34_snap('revoke-conflict');
SELECT pg_temp.ca34_revoke('revoke-conflict', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('resend'), 'idm-k1');
SELECT ok(
  pg_temp.ca34_code('revoke-conflict') = 'idempotency_conflict'
  AND pg_temp.ca34_delta('revoke-conflict') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.iid('resend')) = 'pending',
  '[IDEM-002] revoke key reused for another invitation conflicts and leaves it Pending');

-- resend, reject --------------------------------------------------------------------------------
SELECT pg_temp.ca34_resend('resend', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('resend'), 'idm-k-resend');
SELECT pg_temp.ca34_snap('resend-replay');
SELECT pg_temp.ca34_resend('resend-replay', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('resend'), 'idm-k-resend');
SELECT ok(
  pg_temp.ca34_code('resend') = 'delivery_queued' AND pg_temp.ca34_code('resend-replay') = 'delivery_queued'
  AND (pg_temp.ca34_r('resend-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_delta('resend-replay') = pg_temp.ca34_expect(),
  '[IDEM-001,ID-028] resend replay does not enqueue a duplicate delivery');
SELECT pg_temp.ca34_reject('reject', '00000000-0000-4000-8106-0000000000a2', pg_temp.iid('reject'), 'idm-k-reject');
SELECT pg_temp.ca34_snap('reject-replay');
SELECT pg_temp.ca34_reject('reject-replay', '00000000-0000-4000-8106-0000000000a2', pg_temp.iid('reject'), 'idm-k-reject');
SELECT ok(
  pg_temp.ca34_code('reject') = 'rejected' AND pg_temp.ca34_code('reject-replay') = 'rejected'
  AND (pg_temp.ca34_r('reject-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_delta('reject-replay') = pg_temp.ca34_expect(),
  '[IDEM-001] reject replay returns rejected without a duplicate notification');

-- accept ------------------------------------------------------------------------------------------
SELECT pg_temp.ca34_accept('accept', '00000000-0000-4000-8106-0000000000a1', pg_temp.iid('accept'), 'idm-tok-accept', 'idm-k-accept');
SELECT pg_temp.ca34_snap('accept-replay');
SELECT pg_temp.ca34_accept('accept-replay', '00000000-0000-4000-8106-0000000000a1', pg_temp.iid('accept'), 'idm-tok-accept', 'idm-k-accept');
SELECT ok(
  pg_temp.ca34_code('accept-replay') = 'accepted'
  AND (pg_temp.ca34_r('accept-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_r('accept-replay') ->> 'relationship_id' = pg_temp.ca34_r('accept') ->> 'relationship_id'
  AND pg_temp.ca34_r('accept-replay') ->> 'status' = 'active',
  '[D-1,IDEM-001,ID-028] accept replay returns accepted with the same relationship and its current status');
SELECT ok(
  pg_temp.ca34_code('accept') = 'accepted'
  AND pg_temp.ca34_delta('accept-replay') = pg_temp.ca34_expect()
  AND (SELECT count(*) FROM public.coach_athlete_relationships r JOIN public.athlete_profiles ap ON ap.id = r.athlete_profile_id
       WHERE ap.user_id = '00000000-0000-4000-8106-0000000000a1') = 1,
  '[IDEM-001,ID-028] accept retry creates no duplicate profile, mapping, relationship or receipt');
SELECT ok(
  (SELECT count(*) = 1 AND bool_and(o.channel = 'in_app' AND o.status = 'pending')
   FROM public.notification_outbox o
   WHERE o.resource_id = (pg_temp.ca34_r('accept') ->> 'relationship_id')::uuid
     AND o.template_key = 'coach_athlete_invitation_accepted'),
  '[D-06,IDEM-001] accept and its replay leave exactly one pending in-app acceptance intent');
SELECT pg_temp.ca34_accept('conflict-first', '00000000-0000-4000-8106-0000000000a6', pg_temp.iid('conflict'), 'idm-tok-conflict', 'idm-k-a6');
SELECT pg_temp.ca34_snap('accept-conflict');
SELECT pg_temp.ca34_accept('accept-conflict', '00000000-0000-4000-8106-0000000000a6', pg_temp.iid('conflict_c2'), 'idm-tok-conflict-c2', 'idm-k-a6');
SELECT ok(
  pg_temp.ca34_code('conflict-first') = 'mapping_conflict'
  AND pg_temp.ca34_code('accept-conflict') = 'idempotency_conflict'
  AND pg_temp.ca34_delta('accept-conflict') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.iid('conflict_c2')) = 'pending',
  '[IDEM-002,ID-029] accept key reused for a different invitation conflicts with no side effect');
UPDATE public.coach_athlete_relationships
SET status = 'revoked', revoked_at = now(), revoked_by = '00000000-0000-4000-8106-0000000000c1'
WHERE invitation_id = pg_temp.iid('accept');
SELECT pg_temp.ca34_accept('accept-after-revoke', '00000000-0000-4000-8106-0000000000a1', pg_temp.iid('accept'), 'idm-tok-accept', 'idm-k-accept');
SELECT ok(
  pg_temp.ca34_code('accept-after-revoke') = 'accepted'
  AND pg_temp.ca34_r('accept-after-revoke') ->> 'status' = 'revoked'
  AND NOT (pg_temp.ca34_r('accept-after-revoke') ?| ARRAY['customer_id','mapping_id','athlete_profile_id','token_hash']),
  '[D-1,IDEM-003,IDEM-004] replay after revocation re-reads the current projection (revoked) and discloses no protected identifiers');

-- block, expiry and PD-UX-06 committed outcomes -------------------------------------------------
SELECT pg_temp.ca34_block('block', '00000000-0000-4000-8106-0000000000a3', pg_temp.iid('block'), 'idm-k-block');
SELECT pg_temp.ca34_snap('block-replay');
SELECT pg_temp.ca34_block('block-replay', '00000000-0000-4000-8106-0000000000a3', pg_temp.iid('block'), 'idm-k-block');
SELECT ok(
  pg_temp.ca34_code('block') = 'blocked' AND pg_temp.ca34_code('block-replay') = 'blocked'
  AND (pg_temp.ca34_r('block-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_delta('block-replay') = pg_temp.ca34_expect(),
  '[D-1,IDEM-001,Contract §6] block replay returns blocked without new writes');
SELECT pg_temp.ca34_snap('block-conflict');
SELECT pg_temp.ca34_block('block-conflict', '00000000-0000-4000-8106-0000000000a3', pg_temp.iid('block_c2'), 'idm-k-block');
SELECT ok(
  pg_temp.ca34_code('block-conflict') = 'idempotency_conflict'
  AND pg_temp.ca34_delta('block-conflict') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.iid('block_c2')) = 'pending'
  AND NOT EXISTS (SELECT 1 FROM public.athlete_coach_blocks WHERE coach_user_id = '00000000-0000-4000-8106-0000000000c2'),
  '[D-1,IDEM-002,ID-029] block key reused for another Coach''s invitation conflicts with no block or invalidation');
SELECT pg_temp.ca34_accept('expired', '00000000-0000-4000-8106-0000000000a4', pg_temp.iid('expired'), 'idm-tok-expired', 'idm-k-expired');
SELECT pg_temp.ca34_snap('expired-replay');
SELECT pg_temp.ca34_accept('expired-replay', '00000000-0000-4000-8106-0000000000a4', pg_temp.iid('expired'), 'idm-tok-expired', 'idm-k-expired');
SELECT ok(
  pg_temp.ca34_code('expired') = 'invitation_expired' AND pg_temp.ca34_code('expired-replay') = 'invitation_expired'
  AND (pg_temp.ca34_r('expired-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_delta('expired-replay') = pg_temp.ca34_expect(),
  '[D-1,IDEM-001,Contract §6] expiry materialization replays as invitation_expired without writes');
SELECT pg_temp.ca34_accept('gone', '00000000-0000-4000-8106-0000000000a5', pg_temp.iid('gone'), 'idm-tok-gone', 'idm-k-gone');
SELECT pg_temp.ca34_snap('gone-replay');
SELECT pg_temp.ca34_accept('gone-replay', '00000000-0000-4000-8106-0000000000a5', pg_temp.iid('gone'), 'idm-tok-gone', 'idm-k-gone');
SELECT ok(
  pg_temp.ca34_code('gone') = 'customer_unavailable' AND pg_temp.ca34_code('gone-replay') = 'customer_unavailable'
  AND (pg_temp.ca34_r('gone-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_delta('gone-replay') = pg_temp.ca34_expect(),
  '[D-1,IDEM-001,Contract §6] PD-UX-06 committed rejection replays as customer_unavailable without writes');
SELECT pg_temp.ca34_snap('gone-conflict');
SELECT pg_temp.ca34_accept('gone-conflict', '00000000-0000-4000-8106-0000000000a5', pg_temp.iid('gone'), 'idm-tok-gone', 'idm-k-gone-other');
SELECT ok(
  pg_temp.ca34_code('gone-conflict') = 'invitation_unavailable'
  AND pg_temp.ca34_delta('gone-conflict') = pg_temp.ca34_expect(),
  '[D-1] a new key on an already-terminal invitation still gets the safe unavailable result with no writes');

-- mapping commands --------------------------------------------------------------------------------
SELECT pg_temp.ca34_archive('archive', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('map'), 'idm-k-archive');
SELECT pg_temp.ca34_archive('archive-replay', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('map'), 'idm-k-archive');
SELECT pg_temp.ca34_reactivate('react', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('map'), 'idm-k-react');
SELECT pg_temp.ca34_snap('react-replay');
SELECT pg_temp.ca34_reactivate('react-replay', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('map'), 'idm-k-react');
SELECT ok(
  pg_temp.ca34_code('archive') = 'archived' AND pg_temp.ca34_code('archive-replay') = 'archived'
  AND pg_temp.ca34_code('react') = 'reactivated' AND pg_temp.ca34_code('react-replay') = 'reactivated'
  AND (pg_temp.ca34_r('react-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_delta('react-replay') = pg_temp.ca34_expect(),
  '[IDEM-001] archive and reactivate replays return their original outcomes without writes');

-- Receipt shape and fail-closed envelope --------------------------------------------------------
SELECT ok(
  (SELECT array_agg(column_name::text ORDER BY column_name) FROM information_schema.columns
   WHERE table_schema = 'public' AND table_name = 'operation_idempotency')
    = ARRAY['actor_user_id','completed_at','created_at','idempotency_key','operation','request_hash','resource_id','result_code']
  AND (SELECT octet_length(request_hash) = 32 AND result_code = 'accepted'
              AND position('idm-tok-accept' IN to_jsonb(i)::text) = 0
       FROM public.operation_idempotency i
       WHERE i.actor_user_id = '00000000-0000-4000-8106-0000000000a1' AND i.idempotency_key = 'idm-k-accept'),
  '[RTI §3.5,AC-INV-03] receipts store only a 32-byte request hash and a result code; never the raw token');
INSERT INTO public.operation_idempotency (actor_user_id, operation, idempotency_key, request_hash)
VALUES ('00000000-0000-4000-8106-0000000000c1', 'revoke_coach_athlete_invitation', 'idm-k-incomplete',
        pg_catalog.sha256(convert_to(jsonb_build_object('invitation_id', pg_temp.iid('incomplete'))::text, 'UTF8')));
SELECT pg_temp.ca34_revoke('incomplete', '00000000-0000-4000-8106-0000000000c1', pg_temp.iid('incomplete'), 'idm-k-incomplete');
SELECT ok(
  pg_temp.ca34_r('incomplete') ->> 'sqlstate' = '55000'
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.iid('incomplete')) = 'pending',
  '[IDEM envelope] a committed incomplete receipt fails closed instead of repeating the operation');
SELECT ok(
  pg_temp.ca34_rpc('00000000-0000-4000-8106-0000000000c1',
    $$SELECT to_jsonb(t) FROM public.coach_athlete_claim_idempotency('00000000-0000-4000-8106-0000000000c1', 'x', 'k', '\x00'::bytea) t$$) ->> 'sqlstate' = '42501'
  AND pg_temp.ca34_rpc('00000000-0000-4000-8106-0000000000c1',
    $$SELECT to_jsonb(public.coach_athlete_complete_idempotency('00000000-0000-4000-8106-0000000000c1', 'x', 'k', 'ok', NULL))$$) ->> 'sqlstate' = '42501',
  '[AC-SEC-02] clients cannot call the idempotency claim/complete helpers');

SELECT * FROM finish();
ROLLBACK;
