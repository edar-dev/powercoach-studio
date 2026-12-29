-- CA09-INBOX: recipient-only list, mark-read and open with fresh authorization.
-- Synthetic fixtures only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
\ir helpers/ca09_fixtures.psql
SELECT plan(25);

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8203-0000000000c1';
  v text;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca09.ibx.coach1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8203-0000000000c2', 'ca09.ibx.coach2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8203-0000000000a1', 'ca09.ibx.a1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8203-0000000000a2', 'ca09.ibx.a2@example.test');
  FOREACH v IN ARRAY ARRAY['created','revoked','accepted','rejected','expired'] LOOP
    PERFORM pg_temp.ca34_customer(c1, 'ibx-' || v);
    PERFORM pg_temp.ca09_set(v, pg_temp.ca34_invite(c1, 'ibx-' || v,
      CASE v WHEN 'accepted' THEN 'ca09.ibx.a2@example.test' ELSE 'ca09.ibx.a1@example.test' END, 'ibx-tok-' || v,
      CASE v WHEN 'expired' THEN interval '8 days' ELSE interval '0' END));
  END LOOP;
END
$fixtures$;
SELECT pg_temp.ca09_run();
SELECT pg_temp.ca34_accept('acc', '00000000-0000-4000-8203-0000000000a2', pg_temp.ca09_id('accepted'), 'ibx-tok-accepted', 'ibx-k-1');
SELECT pg_temp.ca09_set('rel', (pg_temp.ca34_r('acc') ->> 'relationship_id')::uuid);
SELECT pg_temp.ca34_revoke('rev', '00000000-0000-4000-8203-0000000000c1', pg_temp.ca09_id('revoked'), 'ibx-k-2');
SELECT pg_temp.ca34_reject('rej', '00000000-0000-4000-8203-0000000000a1', pg_temp.ca09_id('rejected'), 'ibx-k-3');
SELECT pg_temp.ca09_run();

CREATE FUNCTION pg_temp.nid(p_resource text, p_action text) RETURNS uuid LANGUAGE sql AS $$
  SELECT id FROM public.in_app_notifications WHERE resource_id = pg_temp.ca09_id(p_resource)
    AND template_key = 'coach_athlete_invitation_' || p_action
$$;
CREATE FUNCTION pg_temp.u(p text) RETURNS uuid LANGUAGE sql AS $$ SELECT ('00000000-0000-4000-8203-0000000000' || p)::uuid $$;
CREATE FUNCTION pg_temp.list(p_user text, p_args text DEFAULT '') RETURNS jsonb LANGUAGE sql AS $$
  SELECT pg_temp.ca34_rpc(pg_temp.u(p_user), format(
    'SELECT COALESCE(jsonb_agg(to_jsonb(t)), ''[]''::jsonb) FROM public.list_my_in_app_notifications(%s) AS t', p_args))
$$;
CREATE FUNCTION pg_temp.read(p_user text, p_id uuid) RETURNS jsonb LANGUAGE sql AS $$
  SELECT pg_temp.ca34_rpc(pg_temp.u(p_user), format('SELECT public.mark_my_in_app_notification_read(%L)', p_id))
$$;
CREATE FUNCTION pg_temp.open(p_user text, p_id uuid) RETURNS jsonb LANGUAGE sql AS $$
  SELECT pg_temp.ca34_rpc(pg_temp.u(p_user), format('SELECT public.open_my_in_app_notification(%L)', p_id))
$$;

-- List and isolation ------------------------------------------------------------------------------
SELECT is(
  (SELECT jsonb_object_agg(k, jsonb_array_length(pg_temp.list(k))) FROM unnest(ARRAY['c1', 'c2', 'a1', 'a2']) k),
  '{"c1": 3, "c2": 0, "a1": 4, "a2": 1}'::jsonb,
  '[CA09-T12] each recipient lists exactly their own notifications');
SELECT is(
  (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(pg_temp.list('c1') -> 0) k),
  ARRAY['created_at','notification_id','presentation','read_at','resource_id','resource_type','template_key','template_version'],
  '[CA09-T05,CA09-T12] the projection has no event, recipient, email or Customer field');
SELECT is(pg_temp.ca34_rpc(NULL, 'SELECT COALESCE(jsonb_agg(to_jsonb(t)), ''[]''::jsonb) FROM public.list_my_in_app_notifications() t'), '[]'::jsonb,
  '[CA09-T12] an authenticated role without an Auth subject lists nothing');
SELECT is(
  (SELECT count(*) FROM unnest(ARRAY['SELECT to_jsonb(count(*)) FROM public.list_my_in_app_notifications()',
     'SELECT public.mark_my_in_app_notification_read(gen_random_uuid())',
     'SELECT public.open_my_in_app_notification(gen_random_uuid())']) q
   WHERE pg_temp.ca34_rpc(pg_temp.u('a1'), q, 'anon') ->> 'sqlstate' = '42501'),
  3::bigint, '[CA09-T12] anon cannot execute the recipient RPCs');

-- Keyset pagination, including equal timestamps -------------------------------------------------------
INSERT INTO public.in_app_notifications (id, recipient_user_id, event_id, template_key, template_version, resource_type, resource_id, created_at)
SELECT ('00000000-0000-4000-8203-0000000001' || lpad(i::text, 2, '0'))::uuid, pg_temp.u('c2'), gen_random_uuid(),
       'coach_athlete_invitation_rejected', 1, 'invitation', gen_random_uuid(), timestamptz '2026-01-01 00:00:00.123456+00' + (i / 4) * interval '1 microsecond'
FROM generate_series(1, 11) i;
CREATE TEMP TABLE pages (page int, pos int, id text) ON COMMIT DROP;
DO $pages$
DECLARE
  v jsonb := pg_temp.list('c2', 'NULL, NULL, 3');
  n int := 1;
BEGIN
  WHILE jsonb_array_length(v) > 0 LOOP
    INSERT INTO pages SELECT n, o, e ->> 'notification_id' FROM jsonb_array_elements(v) WITH ORDINALITY x(e, o);
    v := pg_temp.list('c2', format('%L, %L, 3', v -> -1 ->> 'created_at', v -> -1 ->> 'notification_id'));
    n := n + 1;
  END LOOP;
END
$pages$;
SELECT is(
  (SELECT array_agg(right(id, 2) ORDER BY page, pos) FROM pages),
  ARRAY['11','10','09','08','07','06','05','04','03','02','01'],
  '[CA09-T12] pages follow created_at DESC, id DESC with no duplicate or omitted row across equal timestamps');
SELECT ok(
  pg_temp.list('c2', '''2026-06-01'', NULL') = '[]'::jsonb AND pg_temp.list('c2', 'NULL, gen_random_uuid()') = '[]'::jsonb
  AND jsonb_array_length(pg_temp.list('c2', 'NULL, NULL, 0')) = 1 AND jsonb_array_length(pg_temp.list('c2', 'NULL, NULL, 100000')) = 11,
  '[CA09-T12] a partial cursor returns nothing and the page size is bounded');

-- Mark read -------------------------------------------------------------------------------------------------
CREATE FUNCTION pg_temp.world() RETURNS text LANGUAGE sql AS $$
  SELECT md5(concat(
    (SELECT string_agg(i::text, '|' ORDER BY i.id) FROM public.coach_athlete_invitations i),
    (SELECT string_agg(r::text, '|' ORDER BY r.id) FROM public.coach_athlete_relationships r),
    (SELECT string_agg(o::text, '|' ORDER BY o.id) FROM public.notification_outbox o),
    (SELECT count(*) FROM public.coach_athlete_audit_events), (SELECT count(*) FROM public.operation_idempotency)))
$$;
INSERT INTO ca34_results VALUES ('world', to_jsonb(pg_temp.world()));
INSERT INTO ca34_results SELECT 'before', to_jsonb(n) - 'read_at' FROM public.in_app_notifications n WHERE id = pg_temp.nid('created', 'created');
SELECT ok(
  (SELECT bool_and(pg_temp.read(k, pg_temp.nid('created', 'created')) = '{"code": "notification_unavailable"}'::jsonb)
   FROM unnest(ARRAY['c1', 'c2', 'a2']) k)
  AND (SELECT read_at IS NULL FROM public.in_app_notifications WHERE id = pg_temp.nid('created', 'created')),
  '[CA09-T12] another user cannot mark a notification read');
SELECT is(pg_temp.read('a1', gen_random_uuid()), '{"code": "notification_unavailable"}'::jsonb,
  '[CA09-T12] an unknown id is indistinguishable from another user''s notification');
INSERT INTO ca34_results VALUES ('read1', pg_temp.read('a1', pg_temp.nid('created', 'created')));
UPDATE public.in_app_notifications SET read_at = read_at - interval '1 hour' WHERE id = pg_temp.nid('created', 'created');
INSERT INTO ca34_results VALUES ('read2', pg_temp.read('a1', pg_temp.nid('created', 'created')));
SELECT ok(
  pg_temp.ca34_code('read1') = 'read' AND pg_temp.ca34_code('read2') = 'read'
  AND (pg_temp.ca34_r('read2') ->> 'read_at')::timestamptz = (pg_temp.ca34_r('read1') ->> 'read_at')::timestamptz - interval '1 hour',
  '[CA09-T13] mark-read is idempotent and keeps the first read time');
SELECT ok(
  pg_temp.world() = pg_temp.ca34_r('world') #>> '{}'
  AND (SELECT to_jsonb(n) - 'read_at' FROM public.in_app_notifications n WHERE id = pg_temp.nid('created', 'created')) = pg_temp.ca34_r('before')
  AND (SELECT count(*) = 1 FROM public.in_app_notifications WHERE read_at IS NOT NULL),
  '[CA09-T13] mark-read changes only read_at of one row; invitations, relationships and outbox are unchanged');

-- Open with fresh authorization ----------------------------------------------------------------------------------
SELECT is(
  pg_temp.open('a1', pg_temp.nid('created', 'created')) - 'notification_id' - 'resource_id',
  jsonb_build_object('code', 'opened', 'resource_type', 'invitation', 'resource', jsonb_build_object('status', 'pending',
    'expires_at', (SELECT expires_at FROM public.coach_athlete_invitations WHERE id = pg_temp.ca09_id('created')))),
  '[CA09-T12,NOT-001] the athlete opens a live invitation with a minimal projection');
SELECT is(
  (SELECT array_agg((o ->> 'code') || ':' || (o ->> 'resource_type') || ':' || (o -> 'resource')::text ORDER BY n)
   FROM (VALUES (1, pg_temp.open('c1', pg_temp.nid('rel', 'accepted'))), (2, pg_temp.open('c1', pg_temp.nid('rejected', 'rejected'))),
                (3, pg_temp.open('c1', pg_temp.nid('expired', 'expired'))), (4, pg_temp.open('a1', pg_temp.nid('revoked', 'revoked')))) v(n, o)),
  ARRAY['opened:relationship:{"status": "active"}', 'opened:invitation:{"status": "rejected"}',
        'opened:invitation:{"status": "expired"}', 'opened:invitation:{"status": "revoked"}'],
  '[CA09-T12] accepted, rejected, expired and revoked open for their authorized recipient');
SELECT ok(
  (SELECT bool_and(pg_temp.open(k, pg_temp.nid('created', 'created')) = '{"code": "notification_unavailable"}'::jsonb)
   FROM unnest(ARRAY['c1', 'c2', 'a2']) k)
  AND pg_temp.open('a1', pg_temp.nid('rel', 'accepted')) = '{"code": "notification_unavailable"}'::jsonb,
  '[CA09-T12] the notification id is not a capability for another user, including the inviting Coach');
SELECT is(pg_temp.open('a1', pg_temp.nid('rejected', 'created')) ->> 'code', 'resource_unavailable',
  '[CA09-T12] a created notification stops opening once the invitation is terminal');

INSERT INTO ca34_results VALUES ('world', to_jsonb(pg_temp.world())) ON CONFLICT (k) DO UPDATE SET r = EXCLUDED.r;
SELECT pg_temp.open('c1', pg_temp.nid('expired', 'expired'));
SELECT ok(
  pg_temp.world() = pg_temp.ca34_r('world') #>> '{}'
  AND (SELECT read_at IS NULL FROM public.in_app_notifications WHERE id = pg_temp.nid('expired', 'expired')),
  '[CA09-T13] opening changes no state');

UPDATE public.coach_athlete_relationships SET status = 'revoked', revoked_at = now(), revoked_by = coach_user_id WHERE id = pg_temp.ca09_id('rel');
SELECT is(pg_temp.open('c1', pg_temp.nid('rel', 'accepted')),
  jsonb_build_object('code', 'resource_unavailable', 'notification_id', pg_temp.nid('rel', 'accepted')),
  '[CA09-T12,NOT-005,NOT-008] a former Coach cannot open the relationship');
SELECT ok(
  EXISTS (SELECT 1 FROM jsonb_array_elements(pg_temp.list('c1')) e WHERE e ->> 'notification_id' = pg_temp.nid('rel', 'accepted')::text),
  '[NOT-008,NOT-009] the historical notification stays listed after access is lost');
UPDATE auth.users SET email = 'ca09.ibx.a1-new@example.test' WHERE id = pg_temp.u('a1');
SELECT ok(
  pg_temp.open('a1', pg_temp.nid('created', 'created')) ->> 'code' = 'resource_unavailable'
  AND pg_temp.open('a1', pg_temp.nid('revoked', 'revoked')) ->> 'code' = 'resource_unavailable',
  '[CA09-T12] an athlete whose verified address changed loses access to the invitation');
UPDATE auth.users SET email = 'ca09.ibx.a1@example.test', email_confirmed_at = NULL WHERE id = pg_temp.u('a1');
SELECT is(pg_temp.open('a1', pg_temp.nid('created', 'created')) ->> 'code', 'resource_unavailable',
  '[CA09-T12] an unverified address does not authorize opening');

-- RLS and direct access --------------------------------------------------------------------------------------------------
SELECT is(
  (SELECT count(*) FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r
   CROSS JOIN unnest(ARRAY['SELECT to_jsonb(count(*)) FROM public.in_app_notifications',
     'WITH x AS (UPDATE public.in_app_notifications SET read_at = now() RETURNING 1) SELECT to_jsonb(count(*)) FROM x',
     'WITH x AS (DELETE FROM public.in_app_notifications RETURNING 1) SELECT to_jsonb(count(*)) FROM x',
     'WITH x AS (INSERT INTO public.in_app_notifications (recipient_user_id, event_id, template_key, template_version, resource_type, resource_id)
        VALUES (''00000000-0000-4000-8203-0000000000a1'', gen_random_uuid(), ''x'', 1, ''invitation'', gen_random_uuid()) RETURNING 1) SELECT to_jsonb(count(*)) FROM x']) q
   WHERE pg_temp.ca34_rpc(pg_temp.u('a1'), q, r) ->> 'sqlstate' = '42501'),
  12::bigint, '[CA09-T12] anon, authenticated and service_role have no direct inbox access');
GRANT coach_athlete_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SELECT is(pg_temp.ca34_rpc(pg_temp.u('a2'), 'SELECT to_jsonb(array_agg(DISTINCT recipient_user_id)) FROM public.in_app_notifications', 'coach_athlete_owner'),
  to_jsonb(ARRAY[pg_temp.u('a2')]), '[CA09-T12] RLS limits even the RPC owner to the current subject''s rows');
SELECT is(pg_temp.ca34_rpc(NULL, 'SELECT to_jsonb(count(*)) FROM public.in_app_notifications', 'coach_athlete_owner'), '0'::jsonb,
  '[CA09-T12] without a subject RLS returns no row');
SELECT is(pg_temp.ca34_rpc(pg_temp.u('a2'), format(
    'WITH x AS (UPDATE public.in_app_notifications SET read_at = now() WHERE id = %L RETURNING 1) SELECT to_jsonb(count(*)) FROM x',
    pg_temp.nid('created', 'created')), 'coach_athlete_owner'), '0'::jsonb,
  '[CA09-T12] RLS prevents a cross-user read marker even without the RPC predicate');
SELECT is(
  (SELECT array_agg(pg_temp.ca34_rpc(pg_temp.u('a2'), q, 'coach_athlete_owner') ->> 'sqlstate') FROM unnest(ARRAY[
    'WITH x AS (UPDATE public.in_app_notifications SET recipient_user_id = recipient_user_id RETURNING 1) SELECT to_jsonb(count(*)) FROM x',
    'WITH x AS (UPDATE public.in_app_notifications SET resource_id = gen_random_uuid() RETURNING 1) SELECT to_jsonb(count(*)) FROM x',
    'WITH x AS (DELETE FROM public.in_app_notifications RETURNING 1) SELECT to_jsonb(count(*)) FROM x']) q),
  ARRAY['42501', '42501', '42501'], '[CA09-T13] the recipient path can change only read_at and cannot delete');
REVOKE coach_athlete_owner FROM postgres;
SELECT ok(
  (SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid = 'public.in_app_notifications'::regclass),
  '[CA09-T12] inbox RLS is enabled and forced');

SELECT * FROM finish();
ROLLBACK;
