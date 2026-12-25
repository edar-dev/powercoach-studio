-- FND-03 migration-derived privilege, RLS and effective-role assertions.
-- Read-only with respect to schema/security configuration. Synthetic rows are
-- inserted only inside a transaction and rolled back before the suite exits.
-- The harness invokes this only against its disposable local PostgreSQL DB.

BEGIN;

DO $fnd03_catalog$
DECLARE
  mismatch_count integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon')
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated')
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
    RAISE EXCEPTION 'FND-03 required Supabase roles are missing';
  END IF;

  -- Effective table privileges are pinned from the retained Supabase PostgreSQL 17
  -- runtime catalog baseline, including platform default ACLs and tracked migration
  -- REVOKE/GRANT deltas. Schema ACLs remain diagnostic-only.
  WITH expected(table_name, role_name, can_select, can_insert, can_update, can_delete,
                 can_truncate, can_references, can_trigger, can_maintain) AS (
    VALUES
      ('billing_entitlements','anon',true,false,false,false,true,true,true,true),
      ('billing_entitlements','authenticated',true,false,false,false,true,true,true,true),
      ('promo_codes','anon',false,false,false,false,false,false,false,false),
      ('promo_codes','authenticated',false,false,false,false,false,false,false,false),
      ('promo_redemptions','anon',true,false,false,false,true,true,true,true),
      ('promo_redemptions','authenticated',true,false,false,false,true,true,true,true),
      ('coupon_requests','anon',true,false,false,false,true,true,true,true),
      ('coupon_requests','authenticated',true,false,false,false,true,true,true,true),
      ('access_waitlist','anon',false,false,false,false,false,false,false,false),
      ('access_waitlist','authenticated',false,false,false,false,false,false,false,false),
      ('coach_entities','anon',false,false,false,false,false,false,false,false),
      ('coach_entities','authenticated',true,true,true,true,true,true,true,true)
  ),
  actual AS (
    SELECT table_name, role_name,
      has_table_privilege(role_name, format('public.%I', table_name), 'SELECT') AS can_select,
      has_table_privilege(role_name, format('public.%I', table_name), 'INSERT') AS can_insert,
      has_table_privilege(role_name, format('public.%I', table_name), 'UPDATE') AS can_update,
      has_table_privilege(role_name, format('public.%I', table_name), 'DELETE') AS can_delete,
      has_table_privilege(role_name, format('public.%I', table_name), 'TRUNCATE') AS can_truncate,
      has_table_privilege(role_name, format('public.%I', table_name), 'REFERENCES') AS can_references,
      has_table_privilege(role_name, format('public.%I', table_name), 'TRIGGER') AS can_trigger,
      has_table_privilege(role_name, format('public.%I', table_name), 'MAINTAIN') AS can_maintain
    FROM expected
  ),
  differences AS (
    (SELECT * FROM expected EXCEPT SELECT * FROM actual)
    UNION ALL
    (SELECT * FROM actual EXCEPT SELECT * FROM expected)
  )
  SELECT count(*) INTO mismatch_count FROM differences;

  IF mismatch_count <> 0 THEN
    RAISE EXCEPTION 'FND-03 effective application table privilege matrix mismatch: % differences', mismatch_count;
  END IF;

  -- All six application tables must retain RLS. FORCE RLS is not migration-defined.
  SELECT count(*) INTO mismatch_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public'
    AND c.relname IN ('billing_entitlements','promo_codes','promo_redemptions',
                      'coupon_requests','access_waitlist','coach_entities')
    AND c.relrowsecurity;
  IF mismatch_count <> 6 THEN
    RAISE EXCEPTION 'FND-03 expected RLS enabled on six application tables; found %', mismatch_count;
  END IF;

  -- Exact migration-defined public policy inventory; unexpected policies fail.
  WITH expected(tablename, policyname, cmd, needs_using, needs_check) AS (
    VALUES
      ('billing_entitlements','billing_entitlements_select_own','SELECT',true,false),
      ('promo_redemptions','promo_redemptions_select_own','SELECT',true,false),
      ('coupon_requests','coupon_requests_select_own','SELECT',true,false),
      ('coach_entities','coach_entities_select_own','SELECT',true,false),
      ('coach_entities','coach_entities_insert_own','INSERT',false,true),
      ('coach_entities','coach_entities_update_own','UPDATE',true,true),
      ('coach_entities','coach_entities_delete_own','DELETE',true,false)
  ),
  actual AS (
    SELECT tablename, policyname, cmd, roles, qual, with_check
    FROM pg_policies
    WHERE schemaname='public'
      AND tablename IN ('billing_entitlements','promo_codes','promo_redemptions',
                        'coupon_requests','access_waitlist','coach_entities')
  ),
  invalid_expected AS (
    SELECT e.*
    FROM expected e
    LEFT JOIN actual a USING (tablename, policyname, cmd)
    WHERE a.policyname IS NULL
       OR a.roles <> ARRAY['authenticated']::name[]
       OR (e.needs_using AND (
            a.qual IS NULL
            OR a.qual !~* 'auth[.]uid[[:space:]]*[(][[:space:]]*[)]'
            OR a.qual !~* 'user_id'
          ))
       OR (NOT e.needs_using AND a.qual IS NOT NULL)
       OR (e.needs_check AND (
            a.with_check IS NULL
            OR a.with_check !~* 'auth[.]uid[[:space:]]*[(][[:space:]]*[)]'
            OR a.with_check !~* 'user_id'
          ))
       OR (NOT e.needs_check AND a.with_check IS NOT NULL)
  ),
  unexpected AS (
    SELECT a.tablename, a.policyname
    FROM actual a
    LEFT JOIN expected e USING (tablename, policyname, cmd)
    WHERE e.policyname IS NULL
  )
  SELECT (SELECT count(*) FROM invalid_expected)
       + (SELECT count(*) FROM unexpected)
    INTO mismatch_count;
  IF mismatch_count <> 0 THEN
    RAISE EXCEPTION 'FND-03 public RLS policy inventory/predicate mismatch: % differences', mismatch_count;
  END IF;

  -- The Storage migration owns exactly four authenticated user-backup policies.
  IF (SELECT relrowsecurity FROM pg_class WHERE oid='storage.objects'::regclass) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FND-03 storage.objects RLS is not enabled by the platform baseline';
  END IF;
  WITH expected(policyname, cmd, needs_using, needs_check) AS (
    VALUES
      ('user_backups_select_own','SELECT',true,false),
      ('user_backups_insert_own','INSERT',false,true),
      ('user_backups_update_own','UPDATE',true,true),
      ('user_backups_delete_own','DELETE',true,false)
  ),
  actual AS (
    SELECT policyname, cmd, roles, qual, with_check
    FROM pg_policies
    WHERE schemaname='storage' AND tablename='objects'
      AND policyname LIKE 'user_backups_%'
  ),
  invalid AS (
    SELECT e.policyname
    FROM expected e
    LEFT JOIN actual a USING (policyname, cmd)
    WHERE a.policyname IS NULL
       OR a.roles <> ARRAY['authenticated']::name[]
       OR (e.needs_using AND (
            a.qual IS NULL OR a.qual !~* 'user-backups'
            OR a.qual !~* 'storage[.]foldername' OR a.qual !~* 'auth[.]uid'
          ))
       OR (NOT e.needs_using AND a.qual IS NOT NULL)
       OR (e.needs_check AND (
            a.with_check IS NULL OR a.with_check !~* 'user-backups'
            OR a.with_check !~* 'storage[.]foldername' OR a.with_check !~* 'auth[.]uid'
          ))
       OR (NOT e.needs_check AND a.with_check IS NOT NULL)
  )
  SELECT count(*) INTO mismatch_count FROM invalid;
  IF mismatch_count <> 0 OR
     (SELECT count(*) FROM pg_policies
      WHERE schemaname='storage' AND tablename='objects'
        AND policyname LIKE 'user_backups_%') <> 4 THEN
    RAISE EXCEPTION 'FND-03 Storage user-backups policy contract mismatch';
  END IF;

  -- None of the seven tracked migrations creates/alters application routines.
  -- Function ACL/owner/SECURITY DEFINER/proconfig inventory is retained by the
  -- catalog snapshot; no unapproved platform-function baseline is invented.
  RAISE NOTICE 'FND-03 catalog PASS: effective table privilege matrix, application RLS/policies and Storage policy contract match tracked migrations';
END
$fnd03_catalog$;

-- Synthetic rows are scoped to this transaction and disappear on ROLLBACK.
INSERT INTO public.billing_entitlements (user_id, plan, status)
VALUES
 ('00000000-0000-4000-8000-0000000000a1','free','none'),
 ('00000000-0000-4000-8000-0000000000b2','free','none');

INSERT INTO public.promo_codes (id, code, active)
VALUES ('00000000-0000-4000-8000-0000000000c3','FND03-LOCAL-ONLY',true);

INSERT INTO public.promo_redemptions (id, promo_code_id, user_id)
VALUES
 ('00000000-0000-4000-8000-0000000000d4','00000000-0000-4000-8000-0000000000c3','00000000-0000-4000-8000-0000000000a1'),
 ('00000000-0000-4000-8000-0000000000e5','00000000-0000-4000-8000-0000000000c3','00000000-0000-4000-8000-0000000000b2');

INSERT INTO public.coupon_requests (id, user_id, email, status)
VALUES
 ('00000000-0000-4000-8000-0000000000f6','00000000-0000-4000-8000-0000000000a1','fnd03.a@example.test','approved'),
 ('00000000-0000-4000-8000-0000000000f7','00000000-0000-4000-8000-0000000000b2','fnd03.b@example.test','approved');

INSERT INTO public.coach_entities (user_id, type, id, payload)
VALUES
 ('00000000-0000-4000-8000-0000000000a1','customer','fnd03-a','{"fixture":"fnd03"}'),
 ('00000000-0000-4000-8000-0000000000b2','customer','fnd03-b','{"fixture":"fnd03"}');

SET LOCAL ROLE authenticated;
-- The default Supabase table grants retain SELECT for anon on these three
-- tables; RLS has no anon policy, so the effective row result must be empty.
RESET ROLE;
SET LOCAL ROLE anon;
DO $fnd03_anon$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.billing_entitlements;
  IF n <> 0 THEN RAISE EXCEPTION 'FND-03 anon unexpectedly read billing_entitlements rows: %', n; END IF;
  SELECT count(*) INTO n FROM public.promo_redemptions;
  IF n <> 0 THEN RAISE EXCEPTION 'FND-03 anon unexpectedly read promo_redemptions rows: %', n; END IF;
  SELECT count(*) INTO n FROM public.coupon_requests;
  IF n <> 0 THEN RAISE EXCEPTION 'FND-03 anon unexpectedly read coupon_requests rows: %', n; END IF;
END
$fnd03_anon$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-0000000000a1',true);

DO $fnd03_role_a$
DECLARE
  n integer;
BEGIN
  SELECT count(*) INTO n FROM public.billing_entitlements;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated A billing isolation failed: %', n; END IF;
  SELECT count(*) INTO n FROM public.promo_redemptions;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated A redemption isolation failed: %', n; END IF;
  SELECT count(*) INTO n FROM public.coupon_requests;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated A coupon-request isolation failed: %', n; END IF;
  SELECT count(*) INTO n FROM public.coach_entities;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated A coach-entity isolation failed: %', n; END IF;
END
$fnd03_role_a$;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-0000000000b2',true);

DO $fnd03_role_b$
DECLARE
  n integer;
BEGIN
  SELECT count(*) INTO n FROM public.billing_entitlements;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated B billing isolation failed: %', n; END IF;
  SELECT count(*) INTO n FROM public.promo_redemptions;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated B redemption isolation failed: %', n; END IF;
  SELECT count(*) INTO n FROM public.coupon_requests;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated B coupon-request isolation failed: %', n; END IF;
  SELECT count(*) INTO n FROM public.coach_entities;
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated B coach-entity isolation failed: %', n; END IF;
END
$fnd03_role_b$;

RESET ROLE;
ROLLBACK;

SELECT 'FND-03 PASS: migration-derived grants, RLS policy catalog and two-user effective-role isolation probes passed; all fixtures rolled back' AS result;
