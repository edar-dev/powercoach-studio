-- CA34-IDENTITY: CA-03 Auth-anchored AthleteProfile identity, privilege boundary
-- and email-change behavior. Synthetic fixtures only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(32);

DO $fixtures$
BEGIN
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8101-0000000000c1', 'ca34.idn.coach1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8101-0000000000c2', 'ca34.idn.coach2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8101-0000000000a1', 'ca34.idn.a1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8101-0000000000a2', 'ca34.idn.a2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8101-0000000000a5', 'ca34.idn.a5@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8101-0000000000a6', 'ca34.idn.a6@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8101-0000000000e3', 'ca34.idn.e3@example.test', false);
  PERFORM pg_temp.ca34_customer('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a2');
  PERFORM pg_temp.ca34_customer('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a4');
  PERFORM pg_temp.ca34_customer('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a5');
  PERFORM pg_temp.ca34_customer('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a6');
  PERFORM pg_temp.ca34_customer('00000000-0000-4000-8101-0000000000c1', 'idn-c1-e3');
  PERFORM pg_temp.ca34_customer('00000000-0000-4000-8101-0000000000c2', 'idn-c2-a6');
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8101-0000000000a1');
END
$fixtures$;

-- Schema-level identity anchor -------------------------------------------------
SELECT throws_ok(
  $$INSERT INTO public.athlete_profiles (user_id) VALUES (NULL)$$, '23502', NULL,
  '[ID-001,AC-ID-01] AthleteProfile Auth link cannot be NULL');
SELECT throws_ok(
  $$INSERT INTO public.athlete_profiles (user_id) VALUES ('00000000-0000-4000-8101-0000000000a1')$$, '23505', NULL,
  '[ID-003,AC-ID-01] one Auth user cannot link to a second AthleteProfile');
SELECT is((SELECT count(*) FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8101-0000000000a1'), 1::bigint,
  '[ID-003] exactly one AthleteProfile remains linked to the Auth user');
SELECT throws_ok(
  $$INSERT INTO public.athlete_profiles (user_id) VALUES ('00000000-0000-4000-8101-00000000ffff')$$, '23503', NULL,
  '[AC-ID-01] AthleteProfile must reference an existing Auth user');
SELECT throws_ok(
  $$DELETE FROM auth.users WHERE id = '00000000-0000-4000-8101-0000000000a1'$$, '23503', NULL,
  '[CA-03 Auth deletion RESTRICT] Auth user with a linked AthleteProfile cannot be deleted');
SELECT ok(
  EXISTS (SELECT 1 FROM auth.users WHERE id = '00000000-0000-4000-8101-0000000000a1')
  AND EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8101-0000000000a1'),
  '[CA-03 Auth deletion RESTRICT] Auth user and AthleteProfile are unchanged after the refused delete');
SELECT columns_are('public', 'athlete_profiles', ARRAY['id', 'user_id', 'created_at', 'updated_at'],
  '[ID-014,AC-ID-02] AthleteProfile has no email, name or phone identity columns');
SELECT is(
  (SELECT count(*) FROM pg_index i
   JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY (i.indkey)
   WHERE i.indrelid IN ('public.athlete_profiles'::regclass, 'public.coach_customer_athlete_mappings'::regclass,
                        'public.athlete_coach_blocks'::regclass, 'public.coach_athlete_relationships'::regclass)
     AND a.attname ~* '(email|name|phone)'),
  0::bigint,
  '[ID-014,AC-ID-02] no identity/mapping/block/relationship index is keyed by email, name or phone');

-- Direct client access is denied on every protected table ----------------------
SELECT pg_temp.ca34_snap('dml');
SELECT is(
  (SELECT count(*) FROM unnest(ARRAY['athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
          'coach_athlete_invitations','coach_athlete_relationships','coach_athlete_audit_events',
          'operation_idempotency','notification_outbox']) AS t(name)
   WHERE COALESCE(pg_temp.ca34_rpc(NULL, format('SELECT to_jsonb(count(*)) FROM public.%I', t.name), 'anon') ->> 'sqlstate', '') <> '42501'),
  0::bigint,
  '[SEC-001,ID-033] anon SELECT is denied (42501) on all eight Coach-Athlete tables');
SELECT is(
  (SELECT count(*) FROM unnest(ARRAY['athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
          'coach_athlete_invitations','coach_athlete_relationships','coach_athlete_audit_events',
          'operation_idempotency','notification_outbox']) AS t(name)
   WHERE COALESCE(pg_temp.ca34_rpc('00000000-0000-4000-8101-0000000000a1',
           format('SELECT to_jsonb(count(*)) FROM public.%I', t.name)) ->> 'sqlstate', '') <> '42501'),
  0::bigint,
  '[SEC-002,ID-033] authenticated SELECT is denied (42501) on all eight Coach-Athlete tables');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8101-0000000000a2',
    $$INSERT INTO public.athlete_profiles (user_id) VALUES ('00000000-0000-4000-8101-0000000000a2') RETURNING to_jsonb(id)$$) ->> 'sqlstate',
  '42501', '[SEC-008,ID-033] authenticated cannot INSERT its own AthleteProfile link');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8101-0000000000a2',
    $$UPDATE public.athlete_profiles SET user_id = '00000000-0000-4000-8101-0000000000a2' RETURNING to_jsonb(id)$$) ->> 'sqlstate',
  '42501', '[SEC-008,ID-033] authenticated cannot rewrite an AthleteProfile Auth link');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8101-0000000000a1',
    $$DELETE FROM public.athlete_profiles RETURNING to_jsonb(id)$$) ->> 'sqlstate',
  '42501', '[SEC-008,ID-033] authenticated cannot DELETE AthleteProfiles');
SELECT is(pg_temp.ca34_delta('dml'), pg_temp.ca34_expect(),
  '[SEC-008,ID-033] denied direct DML leaves every Coach-Athlete table unchanged');

-- Internal helpers and privilege posture ---------------------------------------
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8101-0000000000a1',
    $$SELECT to_jsonb(t) FROM public.coach_athlete_auth_context() AS t$$) ->> 'sqlstate',
  '42501', '[SEC-005,AC-SEC-02] authenticated cannot execute the Auth email helper');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8101-0000000000c1',
    $$SELECT to_jsonb(public.coach_athlete_lock_customer('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a2'))$$) ->> 'sqlstate',
  '42501', '[SEC-005,AC-SEC-02] authenticated cannot execute the Customer row-lock helper');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8101-0000000000c1',
    $$SELECT to_jsonb(public.coach_athlete_encrypt_delivery_secret('x'))$$) ->> 'sqlstate',
  '42501', '[SEC-005,AC-SEC-02] authenticated cannot execute the delivery-secret helper');
SELECT is(
  (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   CROSS JOIN unnest(ARRAY['anon','service_role']) AS r(role_name)
   WHERE n.nspname = 'public'
     AND p.proname IN ('create_coach_athlete_invitation','list_my_coach_invitations','list_my_invitation_inbox',
                       'resend_coach_athlete_invitation','revoke_coach_athlete_invitation','reject_coach_athlete_invitation',
                       'block_coach','accept_coach_athlete_invitation','archive_coach_customer_athlete_mapping',
                       'reactivate_coach_customer_athlete_mapping','coach_athlete_auth_context','coach_athlete_lock_customer',
                       'coach_athlete_encrypt_delivery_secret','coach_athlete_claim_idempotency','coach_athlete_complete_idempotency')
     AND has_function_privilege(r.role_name, p.oid, 'EXECUTE')),
  0::bigint,
  '[SEC-005,AC-SEC-02] anon and service_role cannot execute any Coach-Athlete RPC or helper');
SELECT is(
  (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
   WHERE n.nspname = 'public' AND acl.grantee = 0
     AND p.proname IN ('create_coach_athlete_invitation','list_my_coach_invitations','list_my_invitation_inbox',
                       'resend_coach_athlete_invitation','revoke_coach_athlete_invitation','reject_coach_athlete_invitation',
                       'block_coach','accept_coach_athlete_invitation','archive_coach_customer_athlete_mapping',
                       'reactivate_coach_customer_athlete_mapping','coach_athlete_auth_context','coach_athlete_lock_customer',
                       'coach_athlete_encrypt_delivery_secret','coach_athlete_claim_idempotency','coach_athlete_complete_idempotency',
                       'prevent_coach_athlete_mapping_identity_change','guard_coach_athlete_invitation_update')),
  0::bigint,
  '[SEC-005] PUBLIC has no EXECUTE on any Coach-Athlete routine');
SELECT is(
  (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname IN ('create_coach_athlete_invitation','list_my_coach_invitations','list_my_invitation_inbox',
                       'resend_coach_athlete_invitation','revoke_coach_athlete_invitation','reject_coach_athlete_invitation',
                       'block_coach','accept_coach_athlete_invitation','archive_coach_customer_athlete_mapping',
                       'reactivate_coach_customer_athlete_mapping','coach_athlete_auth_context','coach_athlete_lock_customer',
                       'coach_athlete_encrypt_delivery_secret','coach_athlete_claim_idempotency','coach_athlete_complete_idempotency')
     AND NOT (COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=pg_catalog'])),
  0::bigint,
  '[SEC-006] every Coach-Athlete RPC and helper pins search_path=pg_catalog');
SELECT is(
  (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   CROSS JOIN unnest(COALESCE(p.proargnames, ARRAY[]::text[])) AS a(arg)
   WHERE n.nspname = 'public'
     AND p.proname IN ('create_coach_athlete_invitation','list_my_coach_invitations','list_my_invitation_inbox',
                       'resend_coach_athlete_invitation','revoke_coach_athlete_invitation','reject_coach_athlete_invitation',
                       'block_coach','accept_coach_athlete_invitation','archive_coach_customer_athlete_mapping',
                       'reactivate_coach_customer_athlete_mapping')
     AND a.arg ~* '(actor|coach_user|athlete_profile|user_id|owner|email_confirmed)'),
  0::bigint,
  '[SEC-004] no user-facing RPC accepts a client-supplied actor, Coach, profile or verification argument');
SELECT ok(
  (SELECT NOT rolcanlogin AND NOT rolbypassrls AND NOT rolsuper AND NOT rolcreaterole AND NOT rolcreatedb
   FROM pg_roles WHERE rolname = 'coach_athlete_owner'),
  '[CA-03 function owner] coach_athlete_owner is NOLOGIN, NOBYPASSRLS and has no elevated attributes');

-- Identity is resolved only from auth.uid(), never from email ------------------
-- A1 owned email X and already has a profile. A1 moves to a new address and a
-- different Auth user (A4) is later created with X. A4 accepting an invitation
-- addressed to X must get a new profile; A1's profile is never discovered.
UPDATE auth.users SET email = 'ca34.idn.a1.moved@example.test'
WHERE id = '00000000-0000-4000-8101-0000000000a1';
SELECT pg_temp.ca34_user('00000000-0000-4000-8101-0000000000a4', 'ca34.idn.a1@example.test');
SELECT pg_temp.ca34_invite('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a4', 'ca34.idn.a1@example.test', 'idn-token-a4');
SELECT pg_temp.ca34_accept('a4', '00000000-0000-4000-8101-0000000000a4',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'idn-c1-a4'), 'idn-token-a4', 'idn-accept-a4');
SELECT is(pg_temp.ca34_code('a4'), 'accepted',
  '[ID-014,AC-ID-02] verified recipient with a reused address can accept');
SELECT ok(
  (SELECT count(*) = 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8101-0000000000a4')
  AND (SELECT m.athlete_profile_id FROM public.coach_customer_athlete_mappings m
       WHERE m.coach_user_id = '00000000-0000-4000-8101-0000000000c1' AND m.customer_id = 'idn-c1-a4')
      = (SELECT id FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8101-0000000000a4'),
  '[ID-014,ID-012] acceptance links a new profile for the accepting Auth user, not the profile previously reached by that email');
SELECT ok(
  (SELECT count(*) = 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8101-0000000000a1')
  AND NOT EXISTS (
    SELECT 1 FROM public.coach_customer_athlete_mappings m
    JOIN public.athlete_profiles ap ON ap.id = m.athlete_profile_id
    WHERE ap.user_id = '00000000-0000-4000-8101-0000000000a1'),
  '[ID-014] the other Auth user''s profile is neither claimed, mapped nor merged');

-- ID-026: Auth email changes before acceptance ----------------------------------
SELECT pg_temp.ca34_invite('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a5', 'ca34.idn.a5@example.test', 'idn-token-a5');
UPDATE auth.users SET email = 'ca34.idn.a5.changed@example.test'
WHERE id = '00000000-0000-4000-8101-0000000000a5';
SELECT pg_temp.ca34_snap('a5');
SELECT pg_temp.ca34_accept('a5', '00000000-0000-4000-8101-0000000000a5',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'idn-c1-a5'), 'idn-token-a5', 'idn-accept-a5');
SELECT is(pg_temp.ca34_code('a5'), 'invitation_unavailable',
  '[ID-026,INV-017] old invitation is unusable after the Auth email changed');
SELECT ok(
  pg_temp.ca34_delta('a5') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE customer_id = 'idn-c1-a5') = 'pending',
  '[ID-026,INV-017] mismatch writes nothing to any table and the invitation stays Pending');

-- ID-027: Auth email changes after acceptance -----------------------------------
DO $a6$
DECLARE
  v_profile uuid := pg_temp.ca34_profile('00000000-0000-4000-8101-0000000000a6');
  v_mapping uuid := pg_temp.ca34_mapping('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a6', v_profile);
BEGIN
  PERFORM pg_temp.ca34_relationship('00000000-0000-4000-8101-0000000000c1', 'idn-c1-a6', v_profile, v_mapping,
                                    'ca34.idn.a6@example.test');
END
$a6$;
UPDATE auth.users SET email = 'ca34.idn.a6.new@example.test'
WHERE id = '00000000-0000-4000-8101-0000000000a6';
SELECT pg_temp.ca34_invite('00000000-0000-4000-8101-0000000000c2', 'idn-c2-a6', 'ca34.idn.a6.new@example.test', 'idn-token-a6');
SELECT pg_temp.ca34_snap('a6');
SELECT pg_temp.ca34_accept('a6', '00000000-0000-4000-8101-0000000000a6',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'idn-c2-a6'), 'idn-token-a6', 'idn-accept-a6');
SELECT is(pg_temp.ca34_code('a6'), 'active_relationship_exists',
  '[ID-027,INV-018] after an email change the same Auth-linked identity still owns its Active relationship');
SELECT ok(
  (SELECT count(*) = 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8101-0000000000a6')
  AND (pg_temp.ca34_delta('a6') ->> 'athlete_profiles')::int = 0
  AND (pg_temp.ca34_delta('a6') ->> 'mappings')::int = 0
  AND (pg_temp.ca34_delta('a6') ->> 'relationships')::int = 0
  AND EXISTS (SELECT 1 FROM public.coach_athlete_relationships r
              JOIN public.athlete_profiles ap ON ap.id = r.athlete_profile_id
              WHERE ap.user_id = '00000000-0000-4000-8101-0000000000a6' AND r.status = 'active'
                AND r.coach_user_id = '00000000-0000-4000-8101-0000000000c1'),
  '[ID-027,INV-018] profile, mapping and original relationship are unchanged; no second profile is created');

-- ID-015: unverified Auth email --------------------------------------------------
SELECT pg_temp.ca34_invite('00000000-0000-4000-8101-0000000000c1', 'idn-c1-e3', 'ca34.idn.e3@example.test', 'idn-token-e3');
SELECT pg_temp.ca34_snap('e3');
SELECT pg_temp.ca34_accept('e3', '00000000-0000-4000-8101-0000000000e3',
  (SELECT id FROM public.coach_athlete_invitations WHERE customer_id = 'idn-c1-e3'), 'idn-token-e3', 'idn-accept-e3');
SELECT ok(
  pg_temp.ca34_code('e3') = 'invitation_unavailable'
  AND pg_temp.ca34_delta('e3') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE customer_id = 'idn-c1-e3') = 'pending',
  '[ID-015,INV-002] unverified Auth email cannot accept; no profile or other write; invitation stays Pending');

-- ID-034: inbox projections disclose nothing beyond the verified recipient's own invitations
SELECT pg_temp.ca34_inbox('inbox-e3', '00000000-0000-4000-8101-0000000000e3');
SELECT pg_temp.ca34_inbox('inbox-a2', '00000000-0000-4000-8101-0000000000a2');
SELECT ok(
  pg_temp.ca34_r('inbox-e3') = '[]'::jsonb AND pg_temp.ca34_r('inbox-a2') = '[]'::jsonb,
  '[ID-034,ID-015] inbox is empty for an unverified recipient and for a user with no invitation');
SELECT is(
  (SELECT array_agg(a ORDER BY a) FROM unnest((SELECT proargnames FROM pg_proc
     WHERE oid = 'public.list_my_invitation_inbox(timestamptz,uuid,integer)'::regprocedure)) AS a
   WHERE a NOT LIKE 'p\_%'),
  ARRAY['created_at','expires_at','invitation_id','inviter_label','message'],
  '[ID-034] inbox projection exposes no Customer, Coach, email or token field');

SELECT * FROM finish();
ROLLBACK;
