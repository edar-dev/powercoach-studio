-- CA34-BLOCK: PD-UX-08 block history and enforcement (ID-035..ID-039, INV-012,
-- INV-013, AC-BLOCK-01..06). Synthetic fixtures only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(18);

CREATE TEMP TABLE ca34_ids (k text PRIMARY KEY, id uuid NOT NULL) ON COMMIT DROP;

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8105-0000000000c1';
  c2 uuid := '00000000-0000-4000-8105-0000000000c2';
  p uuid;
  m uuid;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca34.blk.coach1@example.test');
  PERFORM pg_temp.ca34_user(c2, 'ca34.blk.coach2@example.test');

  -- A1: has a profile (from an earlier, revoked relationship); blocks C1 from a Pending invite.
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8105-0000000000a1', 'ca34.blk.a1@example.test');
  p := pg_temp.ca34_profile('00000000-0000-4000-8105-0000000000a1');
  INSERT INTO ca34_ids VALUES ('p_a1', p);
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a1');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a1b');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a1-mapped');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a1-unmapped');
  PERFORM pg_temp.ca34_customer(c2, 'blk-c2-a1');
  m := pg_temp.ca34_mapping(c1, 'blk-c1-a1-mapped', p, true);
  PERFORM pg_temp.ca34_relationship(c1, 'blk-c1-a1-mapped', p, m, 'ca34.blk.a1@example.test', 'revoked');
  INSERT INTO ca34_ids VALUES ('inv_a1', pg_temp.ca34_invite(c1, 'blk-c1-a1', 'ca34.blk.a1@example.test', 'blk-tok-a1'));
  INSERT INTO ca34_ids VALUES ('inv_a1b', pg_temp.ca34_invite(c1, 'blk-c1-a1b', 'CA34.BLK.A1@example.test', 'blk-tok-a1b'));
  INSERT INTO ca34_ids VALUES ('inv_a1_c2', pg_temp.ca34_invite(c2, 'blk-c2-a1', 'ca34.blk.a1@example.test', 'blk-tok-a1-c2'));

  -- A2: first-time invitee without a profile.
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8105-0000000000a2', 'ca34.blk.a2@example.test');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a2');
  INSERT INTO ca34_ids VALUES ('inv_a2', pg_temp.ca34_invite(c1, 'blk-c1-a2', 'ca34.blk.a2@example.test', 'blk-tok-a2'));

  -- A3: unverified; A4: different verified email.
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8105-0000000000a3', 'ca34.blk.a3@example.test', false);
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8105-0000000000a3');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a3');
  INSERT INTO ca34_ids VALUES ('inv_a3', pg_temp.ca34_invite(c1, 'blk-c1-a3', 'ca34.blk.a3@example.test', 'blk-tok-a3'));
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8105-0000000000a4', 'ca34.blk.a4@example.test');
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8105-0000000000a4');

  -- A5: Active relationship with C1 plus a fixture Pending invite from C1 (INV-013).
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8105-0000000000a5', 'ca34.blk.a5@example.test');
  p := pg_temp.ca34_profile('00000000-0000-4000-8105-0000000000a5');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a5');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a5b');
  m := pg_temp.ca34_mapping(c1, 'blk-c1-a5', p);
  INSERT INTO ca34_ids VALUES ('rel_a5', pg_temp.ca34_relationship(c1, 'blk-c1-a5', p, m, 'ca34.blk.a5@example.test'));
  INSERT INTO ca34_ids VALUES ('inv_a5', pg_temp.ca34_invite(c1, 'blk-c1-a5b', 'ca34.blk.a5@example.test', 'blk-tok-a5'));

  -- A6: expired invitation.
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8105-0000000000a6', 'ca34.blk.a6@example.test');
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8105-0000000000a6');
  PERFORM pg_temp.ca34_customer(c1, 'blk-c1-a6');
  INSERT INTO ca34_ids VALUES ('inv_a6', pg_temp.ca34_invite(c1, 'blk-c1-a6', 'ca34.blk.a6@example.test', 'blk-tok-a6', interval '8 days'));
END
$fixtures$;

CREATE FUNCTION pg_temp.bid(p_key text) RETURNS uuid LANGUAGE sql AS $$ SELECT id FROM ca34_ids WHERE k = p_key $$;

-- block_coach from a verified Pending invitation (ID-039, AC-BLOCK-01) -------------------
SELECT pg_temp.ca34_snap('block');
SELECT pg_temp.ca34_block('block', '00000000-0000-4000-8105-0000000000a1', pg_temp.bid('inv_a1'), 'blk-k-a1');
SELECT is(pg_temp.ca34_code('block'), 'blocked', '[ID-039,AC-BLOCK-01] verified invitee with a profile blocks the inviting Coach');
SELECT ok(
  (SELECT count(*) = 1 AND bool_and(b.removed_at IS NULL)
   FROM public.athlete_coach_blocks b
   WHERE b.athlete_profile_id = pg_temp.bid('p_a1') AND b.coach_user_id = '00000000-0000-4000-8105-0000000000c1')
  AND (SELECT count(*) FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8105-0000000000a1') = 1,
  '[ID-039,AC-BLOCK-01] one active block row is created for the Coach derived from the invitation; no profile created');
SELECT ok(
  (SELECT bool_and(status = 'invalidated' AND invalidated_reason = 'coach_blocked')
   FROM public.coach_athlete_invitations WHERE id IN (pg_temp.bid('inv_a1'), pg_temp.bid('inv_a1b')))
  AND pg_temp.ca34_secret_count(pg_temp.bid('inv_a1')) = 0 AND pg_temp.ca34_secret_count(pg_temp.bid('inv_a1b')) = 0
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.bid('inv_a1_c2')) = 'pending',
  '[ID-039] same-Coach/same-email Pending invitations are Invalidated (coach_blocked); other Coaches are untouched');
SELECT is(pg_temp.ca34_delta('block'),
  pg_temp.ca34_expect('{"blocks":1,"invitations_pending":-2,"outbox_with_secret":-2,"audit_events":1,"idempotency":1}'),
  '[ID-039,AC-TX-01] block writes exactly block row, invalidations, audit and receipt');

SELECT pg_temp.ca34_snap('noprofile');
SELECT pg_temp.ca34_block('noprofile', '00000000-0000-4000-8105-0000000000a2', pg_temp.bid('inv_a2'), 'blk-k-a2');
SELECT ok(
  pg_temp.ca34_code('noprofile') = 'block_unavailable'
  AND pg_temp.ca34_delta('noprofile') = pg_temp.ca34_expect()
  AND NOT EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8105-0000000000a2'),
  '[ID-039,AC-BLOCK-01] without an existing profile block is unavailable and creates no profile or block');
SELECT pg_temp.ca34_reject('noprofile-reject', '00000000-0000-4000-8105-0000000000a2', pg_temp.bid('inv_a2'), 'blk-k-a2-reject');
SELECT is(pg_temp.ca34_code('noprofile-reject'), 'rejected', '[ID-039] rejection remains available to a first-time invitee');

SELECT pg_temp.ca34_snap('authfail');
SELECT pg_temp.ca34_block('unverified', '00000000-0000-4000-8105-0000000000a3', pg_temp.bid('inv_a3'), 'blk-k-a3');
SELECT pg_temp.ca34_block('mismatch', '00000000-0000-4000-8105-0000000000a4', pg_temp.bid('inv_a3'), 'blk-k-a4');
SELECT ok(
  pg_temp.ca34_code('unverified') = 'block_unavailable' AND pg_temp.ca34_code('mismatch') = 'block_unavailable'
  AND pg_temp.ca34_delta('authfail') = pg_temp.ca34_expect(),
  '[AC-BLOCK-01,SEC-002] unverified or non-recipient users cannot block; nothing written');

-- Enforcement at invitation creation (ID-035, AC-BLOCK-02) --------------------------------
SELECT pg_temp.ca34_snap('mapped');
SELECT pg_temp.ca34_create('mapped', '00000000-0000-4000-8105-0000000000c1', 'blk-c1-a1-mapped', 'ca34.blk.a1@example.test', 'blk-k-mapped');
SELECT ok(
  pg_temp.ca34_code('mapped') = 'invitation_unavailable'
  AND pg_temp.ca34_delta('mapped') = pg_temp.ca34_expect('{"idempotency":1}'),
  '[ID-035,AC-INV-10,AC-BLOCK-02] a mapped blocked target gets a generic unavailable result; no invitation or delivery');
SELECT pg_temp.ca34_create('unmapped', '00000000-0000-4000-8105-0000000000c1', 'blk-c1-a1-unmapped', 'ca34.blk.a1@example.test', 'blk-k-unmapped');
SELECT is(pg_temp.ca34_code('unmapped'), 'created',
  '[AC-BLOCK-02,ID-036] an unmapped Customer invitation is created without any email-based profile lookup');
SELECT pg_temp.ca34_create('c2-unmapped', '00000000-0000-4000-8105-0000000000c2', 'blk-c2-a1', 'ca34.blk.a1@example.test', 'blk-k-c2');
SELECT ok(
  pg_temp.ca34_code('c2-unmapped') = 'existing_pending'
  AND NOT (pg_temp.ca34_r('c2-unmapped') ?| ARRAY['blocked','block','athlete_profile_id']),
  '[ID-038,AC-BLOCK-05] another Coach learns nothing about the block');

-- Enforcement at verified acceptance (ID-036, AC-BLOCK-03) --------------------------------
SELECT pg_temp.ca34_snap('accept-blocked');
SELECT pg_temp.ca34_accept('accept-blocked', '00000000-0000-4000-8105-0000000000a1',
  (pg_temp.ca34_r('unmapped') ->> 'invitation_id')::uuid,
  pg_temp.ca34_outbox_token((pg_temp.ca34_r('unmapped') ->> 'invitation_id')::uuid), 'blk-k-accept');
SELECT is(pg_temp.ca34_code('accept-blocked'), 'invitation_unavailable',
  '[ID-036,AC-BLOCK-03] blocked acceptance returns the generic unavailable outcome');
SELECT ok(
  pg_temp.ca34_delta('accept-blocked')
    = pg_temp.ca34_expect('{"invitations_pending":-2,"outbox_with_secret":-2,"audit_events":1,"idempotency":1}')
  AND (SELECT bool_and(status = 'invalidated' AND invalidated_reason = 'coach_blocked')
       FROM public.coach_athlete_invitations WHERE recipient_email_normalized = 'ca34.blk.a1@example.test'
         AND id IN ((pg_temp.ca34_r('unmapped') ->> 'invitation_id')::uuid, pg_temp.bid('inv_a1_c2'))),
  '[ID-036,AC-BLOCK-03] same-email Pending group is Invalidated (coach_blocked); no mapping or relationship write');
SELECT ok(
  EXISTS (SELECT 1 FROM public.coach_athlete_audit_events a
          WHERE a.resource_id = (pg_temp.ca34_r('unmapped') ->> 'invitation_id')::uuid
            AND a.event_type = 'invitation_invalidated' AND a.outcome = 'coach_blocked'
            AND a.metadata = '{}'::jsonb),
  '[D-3,Contract 5.4 step 8] blocked acceptance commits one minimal coach_blocked audit event');

-- Block does not revoke an Active relationship (INV-013) -------------------------------------
SELECT pg_temp.ca34_block('active', '00000000-0000-4000-8105-0000000000a5', pg_temp.bid('inv_a5'), 'blk-k-a5');
SELECT ok(
  pg_temp.ca34_code('active') = 'blocked'
  AND (SELECT status = 'active' AND revoked_at IS NULL FROM public.coach_athlete_relationships WHERE id = pg_temp.bid('rel_a5')),
  '[INV-013,AC-BLOCK-01] block prevents future relationships but leaves the Active relationship unchanged');

-- Expired invitation ----------------------------------------------------------------------------
SELECT pg_temp.ca34_snap('expired');
SELECT pg_temp.ca34_block('expired', '00000000-0000-4000-8105-0000000000a6', pg_temp.bid('inv_a6'), 'blk-k-a6');
SELECT ok(
  pg_temp.ca34_code('expired') = 'block_unavailable'
  AND (pg_temp.ca34_delta('expired') ->> 'blocks')::int = 0
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.bid('inv_a6')) = 'expired',
  '[ID-030,AC-BLOCK-01] blocking from an expired invitation materializes Expired and creates no block');

-- No unblock surface; direct access denied (AC-BLOCK-05/06, ID-038) --------------------------
SELECT is(
  (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname ~* '(unblock|list.*block|block.*list)'),
  0::bigint, '[AC-BLOCK-06] no unblock or block-list routine exists');
SELECT throws_ok(
  $$UPDATE public.athlete_coach_blocks SET removed_at = now()$$, '23514', NULL,
  '[AC-BLOCK-06] removed_at is reserved and cannot be set in this slice');
SELECT ok(
  pg_temp.ca34_rpc('00000000-0000-4000-8105-0000000000c1', 'SELECT to_jsonb(count(*)) FROM public.athlete_coach_blocks') ->> 'sqlstate' = '42501'
  AND pg_temp.ca34_rpc('00000000-0000-4000-8105-0000000000a1',
        format($$INSERT INTO public.athlete_coach_blocks (athlete_profile_id, coach_user_id) VALUES (%L, '00000000-0000-4000-8105-0000000000c2') RETURNING to_jsonb(id)$$,
               pg_temp.bid('p_a1'))) ->> 'sqlstate' = '42501',
  '[ID-038,AC-BLOCK-05] Coach cannot read and Athlete cannot write block rows directly');

SELECT * FROM finish();
ROLLBACK;
