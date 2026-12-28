-- CA34-ATOMICITY: AC-TX-01. A fault injected after intermediate writes must roll
-- back every write of the command (profile, mapping, relationship, invitation,
-- block, idempotency receipt, audit and outbox). Faults are transaction-scoped
-- triggers created inside this rolled-back suite on the disposable database only;
-- no migration or production code path contains a fault hook.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(14);

CREATE TEMP TABLE ca34_ids (k text PRIMARY KEY, id uuid NOT NULL) ON COMMIT DROP;
CREATE FUNCTION pg_temp.aid(p_key text) RETURNS uuid LANGUAGE sql AS $$ SELECT id FROM ca34_ids WHERE k = p_key $$;

CREATE FUNCTION public.ca34_injected_fault() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'ca34_injected_fault on %', TG_TABLE_NAME USING ERRCODE = 'P0001';
END
$$;

CREATE FUNCTION pg_temp.arm(p_table text, p_event text DEFAULT 'INSERT') RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('CREATE TRIGGER ca34_fault BEFORE %s ON public.%I FOR EACH ROW EXECUTE FUNCTION public.ca34_injected_fault()',
                 p_event, p_table);
END
$$;
CREATE FUNCTION pg_temp.disarm(p_table text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE format('DROP TRIGGER ca34_fault ON public.%I', p_table);
END
$$;
CREATE FUNCTION pg_temp.faulted(p_key text) RETURNS boolean LANGUAGE sql AS $$
  SELECT pg_temp.ca34_r(p_key) ->> 'sqlstate' = 'P0001'
     AND pg_temp.ca34_r(p_key) ->> 'error' LIKE 'ca34_injected_fault%'
$$;

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8107-0000000000c1';
  c2 uuid := '00000000-0000-4000-8107-0000000000c2';
  p uuid;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca34.atm.coach1@example.test');
  PERFORM pg_temp.ca34_user(c2, 'ca34.atm.coach2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a1', 'ca34.atm.a1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a2', 'ca34.atm.a2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a3', 'ca34.atm.a3@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a4', 'ca34.atm.a4@example.test');
  PERFORM pg_temp.ca34_customer(c1, 'atm-accept');
  PERFORM pg_temp.ca34_customer(c2, 'atm-accept-c2');
  PERFORM pg_temp.ca34_customer(c1, 'atm-create');
  PERFORM pg_temp.ca34_customer(c1, 'atm-reject');
  PERFORM pg_temp.ca34_customer(c1, 'atm-block');
  PERFORM pg_temp.ca34_customer(c1, 'atm-revoke');
  PERFORM pg_temp.ca34_customer(c1, 'atm-gone');
  PERFORM pg_temp.ca34_customer(c1, 'atm-map');
  INSERT INTO ca34_ids VALUES ('accept', pg_temp.ca34_invite(c1, 'atm-accept', 'ca34.atm.a1@example.test', 'atm-tok-accept'));
  INSERT INTO ca34_ids VALUES ('accept_c2', pg_temp.ca34_invite(c2, 'atm-accept-c2', 'ca34.atm.a1@example.test', 'atm-tok-accept-c2'));
  INSERT INTO ca34_ids VALUES ('reject', pg_temp.ca34_invite(c1, 'atm-reject', 'ca34.atm.a2@example.test', 'atm-tok-reject'));
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8107-0000000000a3');
  INSERT INTO ca34_ids VALUES ('block', pg_temp.ca34_invite(c1, 'atm-block', 'ca34.atm.a3@example.test', 'atm-tok-block'));
  INSERT INTO ca34_ids VALUES ('revoke', pg_temp.ca34_invite(c1, 'atm-revoke', 'ca34.atm.x@example.test', 'atm-tok-revoke'));
  INSERT INTO ca34_ids VALUES ('gone', pg_temp.ca34_invite(c1, 'atm-gone', 'ca34.atm.a4@example.test', 'atm-tok-gone'));
  DELETE FROM public.coach_entities WHERE user_id = c1 AND id = 'atm-gone';
  p := pg_temp.ca34_profile(pg_temp.ca34_user('00000000-0000-4000-8107-0000000000b5', 'ca34.atm.b5@example.test'));
  INSERT INTO ca34_ids VALUES ('map', pg_temp.ca34_mapping(c1, 'atm-map', p));

  -- D-2: a second first-time acceptance for the outbox fault.
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a6', 'ca34.atm.a6@example.test');
  PERFORM pg_temp.ca34_customer(c1, 'atm-outbox');
  INSERT INTO ca34_ids VALUES ('outbox', pg_temp.ca34_invite(c1, 'atm-outbox', 'ca34.atm.a6@example.test', 'atm-tok-outbox'));

  -- D-3 branches: customer_unavailable, active_relationship_exists, coach_blocked.
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a7', 'ca34.atm.a7@example.test');
  PERFORM pg_temp.ca34_customer(c1, 'atm-gone2');
  INSERT INTO ca34_ids VALUES ('gone2', pg_temp.ca34_invite(c1, 'atm-gone2', 'ca34.atm.a7@example.test', 'atm-tok-gone2'));
  DELETE FROM public.coach_entities WHERE user_id = c1 AND id = 'atm-gone2';

  p := pg_temp.ca34_profile(pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a8', 'ca34.atm.a8@example.test'));
  PERFORM pg_temp.ca34_customer(c1, 'atm-rel');
  PERFORM pg_temp.ca34_relationship(c1, 'atm-rel', p, pg_temp.ca34_mapping(c1, 'atm-rel', p), 'ca34.atm.a8@example.test');
  PERFORM pg_temp.ca34_customer(c2, 'atm-rel-c2');
  INSERT INTO ca34_ids VALUES ('active', pg_temp.ca34_invite(c2, 'atm-rel-c2', 'ca34.atm.a8@example.test', 'atm-tok-active'));

  p := pg_temp.ca34_profile(pg_temp.ca34_user('00000000-0000-4000-8107-0000000000a9', 'ca34.atm.a9@example.test'));
  INSERT INTO public.athlete_coach_blocks (athlete_profile_id, coach_user_id) VALUES (p, c1);
  PERFORM pg_temp.ca34_customer(c1, 'atm-blocked');
  INSERT INTO ca34_ids VALUES ('blocked', pg_temp.ca34_invite(c1, 'atm-blocked', 'ca34.atm.a9@example.test', 'atm-tok-blocked'));
END
$fixtures$;

-- Acceptance: fault on the final audit write, then on the relationship insert ----------------
SELECT pg_temp.ca34_snap('accept-audit');
SELECT pg_temp.arm('coach_athlete_audit_events');
SELECT pg_temp.ca34_accept('accept-audit', '00000000-0000-4000-8107-0000000000a1', pg_temp.aid('accept'), 'atm-tok-accept', 'atm-k-1');
SELECT pg_temp.disarm('coach_athlete_audit_events');
SELECT ok(
  pg_temp.faulted('accept-audit')
  AND pg_temp.ca34_delta('accept-audit') = pg_temp.ca34_expect()
  AND (SELECT bool_and(status = 'pending') FROM public.coach_athlete_invitations WHERE id IN (pg_temp.aid('accept'), pg_temp.aid('accept_c2')))
  AND pg_temp.ca34_secret_count(pg_temp.aid('accept')) = 1,
  '[AC-TX-01] acceptance fault after profile/mapping/relationship/group writes rolls everything back');
SELECT pg_temp.ca34_snap('accept-rel');
SELECT pg_temp.arm('coach_athlete_relationships');
SELECT pg_temp.ca34_accept('accept-rel', '00000000-0000-4000-8107-0000000000a1', pg_temp.aid('accept'), 'atm-tok-accept', 'atm-k-2');
SELECT pg_temp.disarm('coach_athlete_relationships');
SELECT ok(
  pg_temp.faulted('accept-rel')
  AND pg_temp.ca34_delta('accept-rel') = pg_temp.ca34_expect()
  AND NOT EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8107-0000000000a1'),
  '[AC-TX-01,ID-012] relationship-insert fault removes the just-created profile and mapping');
SELECT pg_temp.ca34_accept('accept-after', '00000000-0000-4000-8107-0000000000a1', pg_temp.aid('accept'), 'atm-tok-accept', 'atm-k-1');
SELECT is(pg_temp.ca34_code('accept-after'), 'accepted',
  '[AC-TX-01,IDEM] after a rolled-back fault the same idempotency key can complete normally (no stale receipt)');

-- Create, reject, revoke, block ------------------------------------------------------------------
SELECT pg_temp.ca34_snap('create');
SELECT pg_temp.arm('notification_outbox');
SELECT pg_temp.ca34_create('create', '00000000-0000-4000-8107-0000000000c1', 'atm-create', 'ca34.atm.r@example.test', 'atm-k-create');
SELECT pg_temp.ca34_reject('reject', '00000000-0000-4000-8107-0000000000a2', pg_temp.aid('reject'), 'atm-k-reject');
SELECT pg_temp.disarm('notification_outbox');
SELECT ok(
  pg_temp.faulted('create') AND pg_temp.faulted('reject')
  AND pg_temp.ca34_delta('create') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.aid('reject')) = 'pending'
  AND pg_temp.ca34_secret_count(pg_temp.aid('reject')) = 1,
  '[AC-TX-01] outbox fault rolls back the invitation insert (create) and the Rejected transition (reject)');
SELECT pg_temp.ca34_snap('revoke-block');
SELECT pg_temp.arm('coach_athlete_audit_events');
SELECT pg_temp.ca34_revoke('revoke', '00000000-0000-4000-8107-0000000000c1', pg_temp.aid('revoke'), 'atm-k-revoke');
SELECT pg_temp.ca34_block('block', '00000000-0000-4000-8107-0000000000a3', pg_temp.aid('block'), 'atm-k-block');
SELECT pg_temp.disarm('coach_athlete_audit_events');
SELECT ok(
  pg_temp.faulted('revoke') AND pg_temp.faulted('block')
  AND pg_temp.ca34_delta('revoke-block') = pg_temp.ca34_expect()
  AND (SELECT bool_and(status = 'pending') FROM public.coach_athlete_invitations WHERE id IN (pg_temp.aid('revoke'), pg_temp.aid('block'))),
  '[AC-TX-01,ID-039] audit fault rolls back the Revoked transition and the block row plus its invalidations');

-- PD-UX-06 committed rejection: invalidation and receipt are one unit -----------------------------
SELECT pg_temp.ca34_snap('gone');
SELECT pg_temp.arm('operation_idempotency', 'UPDATE');
SELECT pg_temp.ca34_accept('gone', '00000000-0000-4000-8107-0000000000a4', pg_temp.aid('gone'), 'atm-tok-gone', 'atm-k-gone');
SELECT pg_temp.disarm('operation_idempotency');
SELECT ok(
  pg_temp.faulted('gone')
  AND pg_temp.ca34_delta('gone') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.aid('gone')) = 'pending',
  '[AC-TX-01,INV-022] a receipt-completion fault also undoes the customer_unavailable group invalidation');

-- Mapping lifecycle ---------------------------------------------------------------------------------
SELECT pg_temp.ca34_snap('archive');
SELECT pg_temp.arm('coach_athlete_audit_events');
SELECT pg_temp.ca34_archive('archive', '00000000-0000-4000-8107-0000000000c1', pg_temp.aid('map'), 'atm-k-archive');
SELECT pg_temp.disarm('coach_athlete_audit_events');
SELECT ok(
  pg_temp.faulted('archive')
  AND pg_temp.ca34_delta('archive') = pg_temp.ca34_expect()
  AND (SELECT archived_at IS NULL FROM public.coach_customer_athlete_mappings WHERE id = pg_temp.aid('map')),
  '[AC-TX-01] archive fault leaves the mapping active and writes no receipt');
SELECT pg_temp.ca34_archive('archive-ok', '00000000-0000-4000-8107-0000000000c1', pg_temp.aid('map'), 'atm-k-archive');
SELECT pg_temp.ca34_snap('react');
SELECT pg_temp.arm('coach_athlete_audit_events');
SELECT pg_temp.ca34_reactivate('react', '00000000-0000-4000-8107-0000000000c1', pg_temp.aid('map'), 'atm-k-react');
SELECT pg_temp.disarm('coach_athlete_audit_events');
SELECT ok(
  pg_temp.ca34_code('archive-ok') = 'archived'
  AND pg_temp.faulted('react')
  AND pg_temp.ca34_delta('react') = pg_temp.ca34_expect()
  AND (SELECT archived_at IS NOT NULL FROM public.coach_customer_athlete_mappings WHERE id = pg_temp.aid('map')),
  '[AC-TX-01] reactivation fault leaves the mapping archived and writes no receipt');

-- D-2: the success outbox intent commits only with everything else ---------------------------
SELECT pg_temp.ca34_snap('outbox');
SELECT pg_temp.arm('notification_outbox');
SELECT pg_temp.ca34_accept('outbox', '00000000-0000-4000-8107-0000000000a6', pg_temp.aid('outbox'), 'atm-tok-outbox', 'atm-k-outbox');
SELECT pg_temp.disarm('notification_outbox');
SELECT ok(
  pg_temp.faulted('outbox')
  AND pg_temp.ca34_delta('outbox') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.aid('outbox')) = 'pending'
  AND NOT EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8107-0000000000a6'),
  '[D-2,AC-TX-01] a failing relationship outbox insert rolls back profile, mapping, relationship, transitions, audit and receipt');

-- D-3: the audit row of each committed rejection is atomic with invalidation and receipt -------
SELECT pg_temp.ca34_snap('d3');
SELECT pg_temp.arm('coach_athlete_audit_events');
SELECT pg_temp.ca34_accept('d3-customer', '00000000-0000-4000-8107-0000000000a7', pg_temp.aid('gone2'), 'atm-tok-gone2', 'atm-k-d3-1');
SELECT pg_temp.ca34_accept('d3-active', '00000000-0000-4000-8107-0000000000a8', pg_temp.aid('active'), 'atm-tok-active', 'atm-k-d3-2');
SELECT pg_temp.ca34_accept('d3-blocked', '00000000-0000-4000-8107-0000000000a9', pg_temp.aid('blocked'), 'atm-tok-blocked', 'atm-k-d3-3');
SELECT pg_temp.disarm('coach_athlete_audit_events');
SELECT ok(
  pg_temp.faulted('d3-customer')
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.aid('gone2')) = 'pending',
  '[D-3,AC-TX-01] customer_unavailable audit fault undoes the invalidation and receipt');
SELECT ok(
  pg_temp.faulted('d3-active')
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.aid('active')) = 'pending',
  '[D-3,AC-TX-01] active_relationship_exists audit fault undoes the invalidation and receipt');
SELECT ok(
  pg_temp.faulted('d3-blocked')
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.aid('blocked')) = 'pending'
  AND pg_temp.ca34_delta('d3') = pg_temp.ca34_expect(),
  '[D-3,AC-TX-01] coach_blocked audit fault undoes the invalidation and receipt; the three faults wrote nothing');

-- Hygiene: no fault hook survives -------------------------------------------------------------------
SELECT is(
  (SELECT count(*) FROM pg_trigger WHERE tgname = 'ca34_fault'), 0::bigint,
  '[AC-TX-01] every injected fault trigger was removed inside the suite');
SELECT is(
  (SELECT count(*) FROM pg_trigger t JOIN pg_proc p ON p.oid = t.tgfoid
   WHERE p.proname = 'ca34_injected_fault' AND t.tgrelid IN (
     SELECT c.oid FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public')),
  0::bigint,
  '[AC-TX-01] no production table retains a fault trigger (function is dropped by ROLLBACK)');

SELECT * FROM finish();
ROLLBACK;
