-- CA09-SECURITY: role, table, column, policy and EXECUTE boundary of the worker and
-- recipient surfaces, by catalog and by behavior. The transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
\ir helpers/ca09_fixtures.psql
SELECT plan(22);

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8204-0000000000c1';
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca09.sec.coach1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8204-0000000000a1', 'ca09.sec.a1@example.test');
  PERFORM pg_temp.ca34_customer(c1, 'sec-1');
  PERFORM pg_temp.ca09_set('inv', pg_temp.ca34_invite(c1, 'sec-1', 'ca09.sec.a1@example.test', 'sec-tok-1'));
END
$fixtures$;

CREATE FUNCTION pg_temp.deny(p_role text, p_sql text) RETURNS boolean LANGUAGE sql AS $$
  SELECT COALESCE(pg_temp.ca34_rpc('00000000-0000-4000-8204-0000000000a1', p_sql, p_role) ->> 'sqlstate', '') = '42501'
$$;

-- Worker role ----------------------------------------------------------------------------------------
SELECT ok(
  (SELECT NOT rolcanlogin AND NOT rolbypassrls AND NOT rolsuper AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication
   FROM pg_roles WHERE rolname = 'coach_athlete_worker'),
  '[CA09-T12] the worker role is NOLOGIN, NOBYPASSRLS and has no administrative attribute');
SELECT ok(
  NOT EXISTS (SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid = m.member WHERE r.rolname = 'coach_athlete_worker')
  AND NOT EXISTS (SELECT 1 FROM pg_roles r WHERE NOT r.rolsuper AND r.rolname <> 'coach_athlete_worker'
                  AND (pg_has_role(r.oid, 'coach_athlete_worker', 'USAGE') OR pg_has_role(r.oid, 'coach_athlete_worker', 'SET'))),
  '[CA09-T12] the worker role belongs to no role and no non-superuser can use or assume it');
SELECT is(
  (SELECT array_agg(s ORDER BY s) FROM unnest(ARRAY['auth', 'extensions', 'vault', 'storage']) s
   WHERE has_schema_privilege('coach_athlete_worker', s, 'USAGE')) , NULL::text[],
  '[CA09-T04] the worker role has no USAGE on auth, extensions, vault or storage');
SELECT is(
  (SELECT array_agg(c.relname || ':' || p ORDER BY c.relname, p)
   FROM pg_class c CROSS JOIN unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER','MAINTAIN']) p
   WHERE c.relnamespace = 'public'::regnamespace AND c.relkind IN ('r', 'p', 'v', 'm')
     AND has_table_privilege('coach_athlete_worker', c.oid, p)),
  NULL::text[], '[CA09-T12] the worker role has no whole-table privilege on any public relation');
SELECT is(
  (SELECT array_agg(DISTINCT c.relname || ':' || p ORDER BY c.relname || ':' || p)
   FROM pg_class c CROSS JOIN unnest(ARRAY['SELECT','INSERT','UPDATE','REFERENCES']) p
   WHERE c.relnamespace = 'public'::regnamespace AND c.relkind IN ('r', 'p', 'v', 'm')
     AND has_any_column_privilege('coach_athlete_worker', c.oid, p)),
  ARRAY['in_app_notifications:INSERT', 'in_app_notifications:SELECT', 'notification_outbox:SELECT', 'notification_outbox:UPDATE'],
  '[CA09-T12] column privileges exist only on the outbox and the inbox');
SELECT is(
  (SELECT array_agg(a.attname::text ORDER BY a.attname) FROM pg_attribute a
   WHERE a.attrelid = 'public.notification_outbox'::regclass AND a.attnum > 0 AND NOT a.attisdropped
     AND NOT has_column_privilege('coach_athlete_worker', a.attrelid, a.attnum, 'SELECT')),
  ARRAY['secret_key_version', 'secret_payload_ciphertext'], '[CA09-T05] ciphertext and key version are the only unreadable outbox columns');
SELECT is(
  (SELECT array_agg(a.attname::text ORDER BY a.attname) FROM pg_attribute a
   WHERE a.attrelid = 'public.notification_outbox'::regclass AND a.attnum > 0 AND NOT a.attisdropped
     AND has_column_privilege('coach_athlete_worker', a.attrelid, a.attnum, 'UPDATE')),
  ARRAY['attempt_count','claimed_by','failed_at','last_error_code','lease_expires_at','lease_token','next_attempt_at','sent_at','status'],
  '[CA09-T12] the worker can change delivery state only, not event identity, payload or recipient');

GRANT coach_athlete_worker TO postgres WITH INHERIT FALSE, SET TRUE;
SELECT is(pg_temp.ca34_rpc(NULL, 'SELECT to_jsonb(array_agg(DISTINCT channel)) FROM public.notification_outbox', 'coach_athlete_worker'),
  '["in_app"]'::jsonb, '[CA09-T01] RLS hides email-channel intents from the worker role');
SELECT ok(
  (SELECT bool_and(pg_temp.deny('coach_athlete_worker', q)) FROM unnest(ARRAY[
    'SELECT to_jsonb(count(*)) FROM public.coach_athlete_invitations',
    'SELECT to_jsonb(count(*)) FROM public.coach_athlete_relationships',
    'SELECT to_jsonb(count(*)) FROM public.athlete_profiles',
    'SELECT to_jsonb(count(*)) FROM public.coach_entities',
    'SELECT to_jsonb(count(*)) FROM auth.users',
    'SELECT to_jsonb(secret_payload_ciphertext) FROM public.notification_outbox',
    'SELECT to_jsonb(public.coach_athlete_resolve_verified_auth_user(''ca09.sec.a1@example.test''))',
    'SELECT to_jsonb(read_at) FROM public.in_app_notifications',
    'SELECT public.revoke_coach_athlete_invitation(gen_random_uuid(), ''k'')']) q),
  '[CA09-T04,CA09-T12] the worker role cannot read invitations, profiles, Auth users, ciphertext or read state, or run a business command');
REVOKE coach_athlete_worker FROM postgres;

-- Server credential ---------------------------------------------------------------------------------------
SELECT ok(
  (SELECT bool_and(pg_temp.deny(r, q)) FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r CROSS JOIN unnest(ARRAY[
    'SELECT to_jsonb(count(*)) FROM public.notification_outbox',
    'WITH x AS (UPDATE public.notification_outbox SET status = ''cancelled'' RETURNING 1) SELECT to_jsonb(count(*)) FROM x',
    'WITH x AS (DELETE FROM public.notification_outbox RETURNING 1) SELECT to_jsonb(count(*)) FROM x',
    'WITH x AS (INSERT INTO public.notification_outbox (event_id, channel, resource_type, resource_id, template_key)
       VALUES (gen_random_uuid(), ''in_app'', ''invitation'', gen_random_uuid(), ''x'') RETURNING 1) SELECT to_jsonb(count(*)) FROM x']) q),
  '[CA09-T12] anon, authenticated and service_role have no direct outbox access');
SELECT is(
  (SELECT array_agg(p.proname::text ORDER BY p.proname) FROM pg_proc p
   WHERE p.pronamespace = 'public'::regnamespace AND has_function_privilege('service_role', p.oid, 'EXECUTE')
     AND pg_get_userbyid(p.proowner) IN ('coach_athlete_owner', 'coach_athlete_worker', 'postgres')
     AND p.proname ~ 'coach_athlete|notification|coach|invitation'),
  ARRAY['claim_notification_outbox','deliver_notification_outbox','fail_notification_outbox','retry_notification_outbox',
        'sweep_expired_coach_athlete_invitations'],
  '[CA09-T12] the server credential reaches exactly the five worker RPCs');
SELECT ok(
  (SELECT bool_and(pg_temp.deny('service_role', q)) FROM unnest(ARRAY[
    'SELECT public.create_coach_athlete_invitation(''sec-1'', ''x@example.test'', NULL, ''k'')',
    'SELECT public.revoke_coach_athlete_invitation(gen_random_uuid(), ''k'')',
    'SELECT public.reject_coach_athlete_invitation(gen_random_uuid(), ''k'')',
    'SELECT public.accept_coach_athlete_invitation(gen_random_uuid(), ''t'', ''k'')',
    'SELECT to_jsonb(public.coach_athlete_expire_due_invitations(1))',
    'SELECT to_jsonb(r) FROM public.coach_athlete_resolve_notification_recipient(''x'', gen_random_uuid(), NULL) r',
    'SELECT to_jsonb(public.coach_athlete_resolve_verified_auth_user(''ca09.sec.a1@example.test''))',
    'SELECT to_jsonb(count(*)) FROM public.list_my_in_app_notifications()']) q),
  '[CA09-T04,CA09-T12] the server credential cannot run business commands, internal helpers or recipient RPCs');
SELECT ok(
  (SELECT bool_and(pg_temp.deny(r, q)) FROM unnest(ARRAY['anon', 'authenticated']) r CROSS JOIN unnest(ARRAY[
    'SELECT public.claim_notification_outbox(''w'')',
    'SELECT public.sweep_expired_coach_athlete_invitations()',
    'SELECT public.deliver_notification_outbox(gen_random_uuid(), gen_random_uuid())',
    'SELECT public.retry_notification_outbox(gen_random_uuid(), gen_random_uuid(), ''delivery_error'')',
    'SELECT public.fail_notification_outbox(gen_random_uuid(), gen_random_uuid(), ''invalid_payload'')',
    'SELECT to_jsonb(public.coach_athlete_resolve_verified_auth_user(''ca09.sec.a1@example.test''))',
    'SELECT to_jsonb(r) FROM public.coach_athlete_resolve_notification_recipient(''x'', gen_random_uuid(), NULL) r',
    'SELECT to_jsonb(p) FROM public.coach_athlete_notification_policy() p']) q),
  '[CA09-T04,CA09-T12] clients cannot run worker RPCs or probe account existence');

-- Function catalog ----------------------------------------------------------------------------------------------
SELECT is(
  (SELECT array_agg(p.proname || ':' || pg_get_userbyid(p.proowner) || ':' || CASE WHEN p.prosecdef THEN 'definer' ELSE 'invoker' END || ':' ||
     (SELECT string_agg(CASE WHEN acl.grantee = 0 THEN 'PUBLIC' ELSE pg_get_userbyid(acl.grantee)::text END, '+' ORDER BY pg_get_userbyid(acl.grantee))
      FROM aclexplode(p.proacl) acl WHERE acl.grantee <> p.proowner) ORDER BY p.proname)
   FROM pg_proc p WHERE p.pronamespace = 'public'::regnamespace AND p.proname IN (
     'coach_athlete_resolve_verified_auth_user','coach_athlete_expire_due_invitations','coach_athlete_resolve_notification_recipient',
     'claim_notification_outbox','deliver_notification_outbox','retry_notification_outbox','fail_notification_outbox',
     'sweep_expired_coach_athlete_invitations','list_my_in_app_notifications','mark_my_in_app_notification_read','open_my_in_app_notification')),
  ARRAY['claim_notification_outbox:coach_athlete_worker:definer:service_role',
        'coach_athlete_expire_due_invitations:coach_athlete_owner:definer:coach_athlete_worker',
        'coach_athlete_resolve_notification_recipient:coach_athlete_owner:definer:coach_athlete_worker',
        'coach_athlete_resolve_verified_auth_user:postgres:definer:coach_athlete_owner',
        'deliver_notification_outbox:coach_athlete_worker:definer:service_role',
        'fail_notification_outbox:coach_athlete_worker:definer:service_role',
        'list_my_in_app_notifications:coach_athlete_owner:definer:authenticated',
        'mark_my_in_app_notification_read:coach_athlete_owner:definer:authenticated',
        'open_my_in_app_notification:coach_athlete_owner:definer:authenticated',
        'retry_notification_outbox:coach_athlete_worker:definer:service_role',
        'sweep_expired_coach_athlete_invitations:coach_athlete_worker:definer:service_role'],
  '[CA09-T12] owner, security mode and exact grantee of every callable CA-09 function');
SELECT is(
  (SELECT array_agg(p.proname::text ORDER BY p.proname) FROM pg_proc p
   WHERE p.pronamespace = 'public'::regnamespace AND pg_get_userbyid(p.proowner) = 'coach_athlete_worker'
     AND NOT p.prosecdef AND p.proacl::text <> '{coach_athlete_worker=X/coach_athlete_worker}'),
  NULL::text[], '[CA09-T12] internal worker helpers are executable only by their owner');
SELECT is(
  (SELECT array_agg(p.proname::text ORDER BY p.proname) FROM pg_proc p
   WHERE p.pronamespace = 'public'::regnamespace
     AND (pg_get_userbyid(p.proowner) IN ('coach_athlete_worker', 'coach_athlete_owner')
          OR p.proname IN ('coach_athlete_resolve_verified_auth_user', 'emit_coach_athlete_invitation_in_app_event'))
     AND (p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog'])),
  NULL::text[], '[CA09-T12] every function pins search_path to pg_catalog');
SELECT ok(NOT EXISTS (
  SELECT 1 FROM pg_proc p WHERE pg_get_userbyid(p.proowner) = 'coach_athlete_worker'
     AND p.prosrc ~* '(^|[^a-z_])(auth|extensions|vault)[.]|public[.](coach_athlete_invitations|coach_athlete_relationships|athlete_profiles)'),
  '[CA09-T04] worker functions contain no direct reference to identity or lifecycle tables');

-- Shadowed objects in the caller's search_path are ignored ---------------------------------------------------------------
CREATE FUNCTION public.random() RETURNS double precision LANGUAGE sql AS $$ SELECT 99::float8 $$;
CREATE FUNCTION public.clock_timestamp() RETURNS timestamptz LANGUAGE sql AS $$ SELECT '-infinity'::timestamptz $$;
SET LOCAL search_path = public, pg_catalog;
INSERT INTO ca34_results VALUES ('shadow', pg_temp.ca09_run());
RESET search_path;
SELECT is(pg_temp.ca34_r('shadow'), '[{"outcome": "delivered"}]'::jsonb, '[CA09-T12] caller search_path shadowing has no effect');

-- Constraints, indexes, policies, retention -----------------------------------------------------------------------------------
SELECT ok(
  (SELECT pg_get_constraintdef(oid) = 'UNIQUE (recipient_user_id, event_id)' FROM pg_constraint WHERE conname = 'in_app_notifications_recipient_event_key')
  AND (SELECT pg_get_constraintdef(oid) LIKE '%failed%' FROM pg_constraint WHERE conname = 'notification_outbox_status_check'),
  '[CA09-T06,CA09-T10] recipient/event uniqueness and the explicit failed status exist');
SELECT is(
  (SELECT array_agg(p.polname || ':' || p.polcmd::text || ':' || (SELECT string_agg(pg_get_userbyid(r)::text, '+') FROM unnest(p.polroles) r) ORDER BY p.polname)
   FROM pg_policy p WHERE p.polrelid IN ('public.in_app_notifications'::regclass, 'public.notification_outbox'::regclass)),
  ARRAY['in_app_notifications_recipient_mark_read:w:coach_athlete_owner', 'in_app_notifications_recipient_select:r:coach_athlete_owner',
        'in_app_notifications_worker_dedup_select:r:coach_athlete_worker', 'in_app_notifications_worker_insert:a:coach_athlete_worker',
        'notification_outbox_function_owner_all:*:coach_athlete_owner', 'notification_outbox_worker_select:r:coach_athlete_worker',
        'notification_outbox_worker_update:w:coach_athlete_worker'],
  '[CA09-T12] exact policy inventory of the outbox and the inbox');
SELECT ok(
  NOT EXISTS (SELECT 1 FROM pg_roles r WHERE NOT r.rolsuper AND r.rolname IN ('anon','authenticated','service_role','coach_athlete_owner','coach_athlete_worker')
              AND has_table_privilege(r.oid, 'public.in_app_notifications', 'DELETE, TRUNCATE'))
  AND NOT EXISTS (SELECT 1 FROM pg_proc WHERE prosrc ~* 'delete\s+from\s+(public[.])?in_app_notifications' AND pronamespace = 'public'::regnamespace)
  AND NOT EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = 'public.in_app_notifications'::regclass AND attname ~ 'expire|ttl|archiv|delet'),
  '[D-05] no notification deletion, archive or expiry path exists');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_extension WHERE extname IN ('pg_cron', 'pg_net')) OR
          NOT EXISTS (SELECT 1 FROM pg_proc WHERE prosrc ~* 'cron[.]schedule' AND pronamespace = 'public'::regnamespace),
  '[CA09-T14] the migration activates no scheduler');

SELECT * FROM finish();
ROLLBACK;
