-- CA34-PRIVILEGE: protected-schema boundary for SECURITY DEFINER RPCs.
-- coach_athlete_owner has no USAGE on auth/extensions/vault; identity, random token
-- and secret encryption are reached only through postgres-owned helpers. Every
-- user-facing RPC is invoked. Synthetic fixtures only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(23);

CREATE TEMP TABLE ca34_ids (k text PRIMARY KEY, id uuid NOT NULL) ON COMMIT DROP;
CREATE FUNCTION pg_temp.pid(p_key text) RETURNS uuid LANGUAGE sql AS $$ SELECT id FROM ca34_ids WHERE k = p_key $$;

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8108-0000000000c1';
  c2 uuid := '00000000-0000-4000-8108-0000000000c2';
  a1 uuid := '00000000-0000-4000-8108-0000000000a1';
  p uuid;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca34.prv.coach1@example.test');
  PERFORM pg_temp.ca34_user(c2, 'ca34.prv.coach2@example.test');
  PERFORM pg_temp.ca34_user(a1, 'ca34.prv.a1@example.test');
  PERFORM pg_temp.ca34_customer(c1, 'prv-c1-1');
  PERFORM pg_temp.ca34_customer(c1, 'prv-c1-2');
  PERFORM pg_temp.ca34_customer(c1, 'prv-c1-3');
  PERFORM pg_temp.ca34_customer(c2, 'prv-c2-1');
  p := pg_temp.ca34_profile(pg_temp.ca34_user('00000000-0000-4000-8108-0000000000a2', 'ca34.prv.a2@example.test'));
  INSERT INTO ca34_ids VALUES ('m_c1', pg_temp.ca34_mapping(c1, 'prv-c1-3', p, true));
  INSERT INTO ca34_ids VALUES ('inv_c2', pg_temp.ca34_invite(c2, 'prv-c2-1', 'ca34.prv.a1@example.test', 'prv-tok-c2'));
END
$fixtures$;

-- Schema privileges of the function owner ------------------------------------------------
SELECT ok(NOT has_schema_privilege('coach_athlete_owner', 'auth', 'USAGE'),
  '[SEC-005,RPC-PRIV] coach_athlete_owner has no USAGE on schema auth');
SELECT ok(NOT has_schema_privilege('coach_athlete_owner', 'extensions', 'USAGE'),
  '[SEC-005,RPC-PRIV] coach_athlete_owner has no USAGE on schema extensions');
SELECT ok(
  NOT has_schema_privilege('coach_athlete_owner', 'vault', 'USAGE')
  AND NOT has_schema_privilege('coach_athlete_owner', 'auth', 'CREATE')
  AND NOT has_schema_privilege('coach_athlete_owner', 'extensions', 'CREATE')
  AND NOT has_schema_privilege('coach_athlete_owner', 'public', 'CREATE'),
  '[SEC-005,RPC-PRIV] coach_athlete_owner has no vault USAGE and no CREATE on auth/extensions/public');

-- Behavioral proof as the function owner (temporary in-transaction SET membership) ---------
GRANT coach_athlete_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1', 'SELECT to_jsonb(auth.uid())', 'coach_athlete_owner') ->> 'sqlstate',
  '42501', '[RPC-PRIV] direct auth.uid() as the RPC owner fails: reintroducing direct auth access would break every RPC');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1',
    $$SELECT to_jsonb(extensions.digest('x'::bytea, 'sha256'))$$, 'coach_athlete_owner') ->> 'sqlstate',
  '42501', '[RPC-PRIV] direct extensions.digest() as the RPC owner fails');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1',
    'SELECT to_jsonb(extensions.gen_random_bytes(32))', 'coach_athlete_owner') ->> 'sqlstate',
  '42501', '[RPC-PRIV] direct extensions.gen_random_bytes() as the RPC owner fails');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1',
    'SELECT to_jsonb(user_id) FROM public.coach_athlete_auth_context()', 'coach_athlete_owner') #>> '{}',
  '00000000-0000-4000-8108-0000000000c1',
  '[RPC-PRIV,SEC-004] the Auth context helper is the owner''s working identity path');
SELECT ok(
  (SELECT r ->> 0 ~ '^[0-9a-f]{64}$' AND r ->> 1 ~ '^[0-9a-f]{64}$' AND r ->> 0 <> r ->> 1
   FROM (SELECT pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1',
           'SELECT jsonb_build_array(public.coach_athlete_generate_delivery_token(), public.coach_athlete_generate_delivery_token())',
           'coach_athlete_owner') AS r) AS s),
  '[RPC-PRIV,AC-INV-03] the token helper yields distinct 32-byte hex tokens for the owner');
SELECT ok(NOT (pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1',
    $$SELECT to_jsonb(encode(pg_catalog.sha256(convert_to('ca34-vector', 'UTF8')), 'hex'))$$, 'coach_athlete_owner') ? 'sqlstate'),
  '[RPC-PRIV] core sha256() is callable by the owner without any schema privilege');
REVOKE coach_athlete_owner FROM postgres;
SELECT is(pg_catalog.sha256('ca34-vector'::bytea), extensions.digest('ca34-vector'::bytea, 'sha256'),
  '[RPC-PRIV,AC-INV-03] pg_catalog.sha256 is bit-identical to extensions.digest(..., ''sha256'')');

-- Static regression guard and helper ACLs -------------------------------------------------
SELECT is(
  (SELECT count(*) FROM pg_proc p JOIN pg_roles r ON r.oid = p.proowner
   WHERE r.rolname = 'coach_athlete_owner' AND p.prosrc ~* '(^|[^a-z_])(auth|extensions|vault)[.]'),
  0::bigint,
  '[RPC-PRIV] no coach_athlete_owner routine references the auth, extensions or vault schemas directly');
SELECT is(
  (SELECT array_agg(p.proname || ':' || pg_get_userbyid(p.proowner) || ':' || p.prosecdef || ':'
                    || array_to_string(p.proconfig, ',') || ':' ||
                    (SELECT string_agg(COALESCE(pg_get_userbyid(NULLIF(acl.grantee, 0)), 'PUBLIC') || '=' || acl.privilege_type, ','
                       ORDER BY COALESCE(pg_get_userbyid(NULLIF(acl.grantee, 0)), 'PUBLIC'))
                     FROM aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl)
                    ORDER BY p.proname)
   FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname IN ('coach_athlete_auth_context', 'coach_athlete_lock_customer',
                       'coach_athlete_encrypt_delivery_secret', 'coach_athlete_generate_delivery_token')),
  ARRAY[
    'coach_athlete_auth_context:postgres:true:search_path=pg_catalog:coach_athlete_owner=EXECUTE,postgres=EXECUTE',
    'coach_athlete_encrypt_delivery_secret:postgres:true:search_path=pg_catalog:coach_athlete_owner=EXECUTE,postgres=EXECUTE',
    'coach_athlete_generate_delivery_token:postgres:true:search_path=pg_catalog:coach_athlete_owner=EXECUTE,postgres=EXECUTE',
    'coach_athlete_lock_customer:postgres:true:search_path=pg_catalog:coach_athlete_owner=EXECUTE,postgres=EXECUTE'
  ],
  '[SEC-005,SEC-006,RPC-PRIV] protected-schema helpers: postgres-owned DEFINER, pinned search_path, EXECUTE only owner and coach_athlete_owner');
SELECT is(
  (SELECT count(*) FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS r(role_name)
   CROSS JOIN unnest(ARRAY[
     'SELECT to_jsonb(public.coach_athlete_generate_delivery_token())',
     'SELECT to_jsonb(t) FROM public.coach_athlete_auth_context() AS t',
     'SELECT to_jsonb(public.coach_athlete_encrypt_delivery_secret(''x''))',
     'SELECT to_jsonb(public.coach_athlete_lock_customer(''00000000-0000-4000-8108-0000000000c1'', ''prv-c1-1''))']) AS q(sql)
   WHERE COALESCE(pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1', q.sql, r.role_name) ->> 'sqlstate', '') <> '42501'),
  0::bigint,
  '[SEC-005,AC-SEC-02] anon, authenticated and service_role cannot call any protected-schema helper (behavioral)');

-- Every RPC: anon denied, authenticated executes --------------------------------------------
CREATE TEMP TABLE ca34_rpc_calls (rpc text, sql text) ON COMMIT DROP;
INSERT INTO ca34_rpc_calls VALUES
  ('create', $$SELECT public.create_coach_athlete_invitation('prv-c1-1', 'ca34.prv.a1@example.test', NULL, 'prv-k-%s')$$),
  ('list', $$SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]') FROM public.list_my_coach_invitations() t$$),
  ('inbox', $$SELECT COALESCE(jsonb_agg(to_jsonb(t)), '[]') FROM public.list_my_invitation_inbox() t$$),
  ('resend', $$SELECT public.resend_coach_athlete_invitation('00000000-0000-4000-8108-00000000dead', 'prv-k-%s')$$),
  ('revoke', $$SELECT public.revoke_coach_athlete_invitation('00000000-0000-4000-8108-00000000dead', 'prv-k-%s')$$),
  ('reject', $$SELECT public.reject_coach_athlete_invitation('00000000-0000-4000-8108-00000000dead', 'prv-k-%s')$$),
  ('block', $$SELECT public.block_coach('00000000-0000-4000-8108-00000000dead', 'prv-k-%s')$$),
  ('accept', $$SELECT public.accept_coach_athlete_invitation('00000000-0000-4000-8108-00000000dead', 'x', 'prv-k-%s')$$),
  ('archive', $$SELECT public.archive_coach_customer_athlete_mapping('00000000-0000-4000-8108-00000000dead', 'prv-k-%s')$$),
  ('reactivate', $$SELECT public.reactivate_coach_customer_athlete_mapping('00000000-0000-4000-8108-00000000dead', 'prv-k-%s')$$);
SELECT pg_temp.ca34_snap('anon');
SELECT is(
  (SELECT count(*) FROM ca34_rpc_calls c
   WHERE COALESCE(pg_temp.ca34_rpc(NULL, format(c.sql, 'anon-' || c.rpc), 'anon') ->> 'sqlstate', '') <> '42501'),
  0::bigint, '[SEC-001] anon is denied EXECUTE on all ten RPCs');
SELECT is(pg_temp.ca34_delta('anon'), pg_temp.ca34_expect(), '[SEC-001] denied anon calls write nothing');
SELECT is(
  (SELECT string_agg(c.rpc || '=' || (r ->> 'sqlstate'), ',')
   FROM ca34_rpc_calls c
   CROSS JOIN LATERAL pg_temp.ca34_rpc('00000000-0000-4000-8108-0000000000c1', format(c.sql, 'auth-' || c.rpc)) AS r
   WHERE r ? 'sqlstate'),
  NULL,
  '[RPC-PRIV] an authenticated Coach executes all ten RPCs without any permission or runtime error');

-- Identity derivation and forging attempts ----------------------------------------------------
SELECT pg_temp.ca34_snap('forge');
SELECT pg_temp.ca34_create('ghost', '00000000-0000-4000-8108-00000000beef', 'prv-c1-2', 'ca34.prv.a1@example.test', 'prv-k-ghost');
SELECT pg_temp.ca34_create('spoof', '00000000-0000-4000-8108-0000000000c2', 'prv-c1-2', 'ca34.prv.a1@example.test', 'prv-k-spoof');
SELECT ok(
  pg_temp.ca34_code('ghost') = 'unauthenticated'
  AND pg_temp.ca34_code('spoof') = 'customer_unavailable'
  AND (pg_temp.ca34_delta('forge') - 'idempotency') = (pg_temp.ca34_expect() - 'idempotency'),
  '[SEC-004] a subject without an Auth user is unauthenticated; another Coach cannot act on C1''s Customer');
SELECT pg_temp.ca34_snap('athlete');
SELECT pg_temp.ca34_create('athlete-create', '00000000-0000-4000-8108-0000000000a1', 'prv-c1-2', 'ca34.prv.x@example.test', 'prv-k-a-create');
SELECT pg_temp.ca34_revoke('athlete-revoke', '00000000-0000-4000-8108-0000000000a1', pg_temp.pid('inv_c2'), 'prv-k-a-revoke');
SELECT pg_temp.ca34_resend('athlete-resend', '00000000-0000-4000-8108-0000000000a1', pg_temp.pid('inv_c2'), 'prv-k-a-resend');
SELECT pg_temp.ca34_archive('athlete-archive', '00000000-0000-4000-8108-0000000000a1', pg_temp.pid('m_c1'), 'prv-k-a-archive');
SELECT pg_temp.ca34_reactivate('athlete-react', '00000000-0000-4000-8108-0000000000a1', pg_temp.pid('m_c1'), 'prv-k-a-react');
SELECT pg_temp.ca34_reject('coach-reject', '00000000-0000-4000-8108-0000000000c1', pg_temp.pid('inv_c2'), 'prv-k-c-reject');
SELECT pg_temp.ca34_accept('coach-accept', '00000000-0000-4000-8108-0000000000c1', pg_temp.pid('inv_c2'), 'prv-tok-c2', 'prv-k-c-accept');
SELECT pg_temp.ca34_block('coach-block', '00000000-0000-4000-8108-0000000000c1', pg_temp.pid('inv_c2'), 'prv-k-c-block');
SELECT ok(
  pg_temp.ca34_code('athlete-create') = 'customer_unavailable'
  AND pg_temp.ca34_code('athlete-revoke') = 'invitation_unavailable'
  AND pg_temp.ca34_code('athlete-resend') = 'invitation_unavailable'
  AND pg_temp.ca34_code('athlete-archive') = 'mapping_unavailable'
  AND pg_temp.ca34_code('athlete-react') = 'mapping_unavailable',
  '[SEC-002,SEC-009] an Athlete cannot perform Coach-only operations on others'' resources');
SELECT ok(
  pg_temp.ca34_code('coach-reject') = 'invitation_unavailable'
  AND pg_temp.ca34_code('coach-accept') = 'invitation_unavailable'
  AND pg_temp.ca34_code('coach-block') = 'block_unavailable',
  '[SEC-002,SEC-009] a Coach cannot perform recipient-only operations on someone else''s invitation');
SELECT ok(
  (pg_temp.ca34_delta('athlete') - 'idempotency') = (pg_temp.ca34_expect() - 'idempotency')
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.pid('inv_c2')) = 'pending'
  AND (SELECT archived_at IS NOT NULL FROM public.coach_customer_athlete_mappings WHERE id = pg_temp.pid('m_c1')),
  '[SEC-002] refused cross-tenant operations change no invitation, mapping, profile, relationship, block, audit or outbox row');

-- Crypto correctness end to end, with search_path shadowing --------------------------------
CREATE FUNCTION public.sha256(bytea) RETURNS bytea LANGUAGE sql AS $$ SELECT '\x00'::bytea $$;
CREATE FUNCTION public.encode(bytea, text) RETURNS text LANGUAGE sql AS $$ SELECT 'shadowed' $$;
GRANT EXECUTE ON FUNCTION public.sha256(bytea), public.encode(bytea, text) TO PUBLIC;
SET LOCAL search_path = public, pg_catalog;
SELECT pg_temp.ca34_create('crypto', '00000000-0000-4000-8108-0000000000c1', 'prv-c1-2', 'ca34.prv.a1@example.test', 'prv-k-crypto');
RESET search_path;
SELECT ok(
  pg_temp.ca34_code('crypto') = 'created'
  AND (SELECT pg_temp.ca34_outbox_token(i.id) ~ '^[0-9a-f]{64}$'
              AND octet_length(i.token_hash) = 32
              AND i.token_hash = pg_catalog.sha256(convert_to(pg_temp.ca34_outbox_token(i.id), 'UTF8'))
       FROM public.coach_athlete_invitations i WHERE i.id = (pg_temp.ca34_r('crypto') ->> 'invitation_id')::uuid),
  '[AC-INV-03,SEC-006] token is 32 random bytes, hash is SHA-256 and the ciphertext decrypts, despite caller search_path shadowing');
SELECT pg_temp.ca34_accept('crypto-accept', '00000000-0000-4000-8108-0000000000a1',
  (pg_temp.ca34_r('crypto') ->> 'invitation_id')::uuid,
  pg_temp.ca34_outbox_token((pg_temp.ca34_r('crypto') ->> 'invitation_id')::uuid), 'prv-k-crypto-accept');
SELECT is(pg_temp.ca34_code('crypto-accept'), 'accepted',
  '[AC-INV-03,RPC-PRIV] the delivered token verifies through acceptance (end-to-end hash/encrypt/decrypt)');
SELECT ok(
  (SELECT count(*) = 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8108-0000000000a1')
  AND (SELECT r.coach_user_id = '00000000-0000-4000-8108-0000000000c1'
       FROM public.coach_athlete_relationships r WHERE r.id = (pg_temp.ca34_r('crypto-accept') ->> 'relationship_id')::uuid),
  '[SEC-004,RPC-PRIV] acceptance binds the profile to the JWT subject resolved through the Auth context helper');

SELECT * FROM finish();
ROLLBACK;
