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
     OR NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role')
     OR (SELECT count(*) FROM pg_roles
         WHERE rolname IN ('coach_athlete_owner','coach_athlete_worker')
           AND NOT rolcanlogin AND NOT rolbypassrls AND NOT rolsuper) <> 2 THEN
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
      ('coach_entities','authenticated',true,true,true,true,true,true,true,true),
      ('athlete_profiles','anon',false,false,false,false,false,false,false,false),
      ('athlete_profiles','authenticated',false,false,false,false,false,false,false,false),
      ('athlete_profiles','coach_athlete_owner',true,true,true,true,false,false,false,false),
      ('coach_customer_athlete_mappings','anon',false,false,false,false,false,false,false,false),
      ('coach_customer_athlete_mappings','authenticated',false,false,false,false,false,false,false,false),
      ('coach_customer_athlete_mappings','coach_athlete_owner',true,true,true,true,false,false,false,false),
      ('athlete_coach_blocks','anon',false,false,false,false,false,false,false,false),
      ('athlete_coach_blocks','authenticated',false,false,false,false,false,false,false,false),
      ('athlete_coach_blocks','coach_athlete_owner',true,true,true,true,false,false,false,false),
      ('coach_athlete_invitations','anon',false,false,false,false,false,false,false,false),
      ('coach_athlete_invitations','authenticated',false,false,false,false,false,false,false,false),
      ('coach_athlete_invitations','coach_athlete_owner',true,true,true,true,false,false,false,false),
      ('coach_athlete_relationships','anon',false,false,false,false,false,false,false,false),
      ('coach_athlete_relationships','authenticated',false,false,false,false,false,false,false,false),
      ('coach_athlete_relationships','coach_athlete_owner',true,true,true,true,false,false,false,false),
      ('coach_athlete_audit_events','anon',false,false,false,false,false,false,false,false),
      ('coach_athlete_audit_events','authenticated',false,false,false,false,false,false,false,false),
      ('coach_athlete_audit_events','coach_athlete_owner',true,true,false,false,false,false,false,false),
      ('operation_idempotency','anon',false,false,false,false,false,false,false,false),
      ('operation_idempotency','authenticated',false,false,false,false,false,false,false,false),
      ('operation_idempotency','coach_athlete_owner',true,true,true,true,false,false,false,false),
      ('notification_outbox','anon',false,false,false,false,false,false,false,false),
      ('notification_outbox','authenticated',false,false,false,false,false,false,false,false),
      ('notification_outbox','coach_athlete_owner',true,true,true,true,false,false,false,false),
      -- CA-09: the server credential and the worker role have no whole-table access.
      ('notification_outbox','service_role',false,false,false,false,false,false,false,false),
      ('notification_outbox','coach_athlete_worker',false,false,false,false,false,false,false,false),
      ('in_app_notifications','anon',false,false,false,false,false,false,false,false),
      ('in_app_notifications','authenticated',false,false,false,false,false,false,false,false),
      ('in_app_notifications','service_role',false,false,false,false,false,false,false,false),
      ('in_app_notifications','coach_athlete_owner',true,false,false,false,false,false,false,false),
      ('in_app_notifications','coach_athlete_worker',false,false,false,false,false,false,false,false),
      ('coach_athlete_invitations','coach_athlete_worker',false,false,false,false,false,false,false,false),
      ('coach_athlete_relationships','coach_athlete_worker',false,false,false,false,false,false,false,false),
      ('athlete_profiles','coach_athlete_worker',false,false,false,false,false,false,false,false)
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

  -- CA-09 column-level privileges. Ciphertext columns must stay outside the worker's set.
  WITH expected(table_name, role_name, privilege, columns) AS (
    VALUES
      ('notification_outbox','coach_athlete_worker','SELECT',
       'attempt_count,channel,claimed_by,created_at,event_id,failed_at,id,last_error_code,lease_expires_at,lease_token,next_attempt_at,payload,recipient_user_id,resource_id,resource_type,sent_at,status,template_key'),
      ('notification_outbox','coach_athlete_worker','UPDATE',
       'attempt_count,claimed_by,failed_at,last_error_code,lease_expires_at,lease_token,next_attempt_at,sent_at,status'),
      ('notification_outbox','coach_athlete_worker','INSERT',NULL),
      ('in_app_notifications','coach_athlete_worker','SELECT','event_id,id,recipient_user_id'),
      ('in_app_notifications','coach_athlete_worker','INSERT',
       'event_id,presentation,recipient_user_id,resource_id,resource_type,template_key,template_version'),
      ('in_app_notifications','coach_athlete_worker','UPDATE',NULL),
      ('in_app_notifications','coach_athlete_owner','UPDATE','read_at'),
      ('in_app_notifications','coach_athlete_owner','INSERT',NULL)
  )
  SELECT count(*) INTO mismatch_count
  FROM expected e
  WHERE e.columns IS DISTINCT FROM (
    SELECT string_agg(a.attname, ',' ORDER BY a.attname)
    FROM pg_attribute a
    WHERE a.attrelid = format('public.%I', e.table_name)::regclass
      AND a.attnum > 0 AND NOT a.attisdropped
      AND has_column_privilege(e.role_name, a.attrelid, a.attnum, e.privilege)
  );
  IF mismatch_count <> 0 THEN
    RAISE EXCEPTION 'FND-03 CA-09 column privilege mismatch: % entries', mismatch_count;
  END IF;

  -- Every application table must retain RLS; Coach-Athlete tables additionally FORCE RLS.
  SELECT count(*) INTO mismatch_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public'
    AND c.relname IN ('billing_entitlements','promo_codes','promo_redemptions',
                      'coupon_requests','access_waitlist','coach_entities',
                      'athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
                      'coach_athlete_invitations','coach_athlete_relationships',
                      'coach_athlete_audit_events','operation_idempotency','notification_outbox',
                      'in_app_notifications')
    AND c.relrowsecurity;
  IF mismatch_count <> 15 THEN
    RAISE EXCEPTION 'FND-03 expected RLS enabled on fifteen application tables; found %', mismatch_count;
  END IF;

  -- All nine Coach-Athlete tables must force RLS, not merely enable it.
  SELECT count(*) INTO mismatch_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public'
    AND c.relname IN ('athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
                      'coach_athlete_invitations','coach_athlete_relationships',
                      'coach_athlete_audit_events','operation_idempotency','notification_outbox',
                      'in_app_notifications')
    AND c.relforcerowsecurity;
  IF mismatch_count <> 9 THEN
    RAISE EXCEPTION 'FND-03 expected FORCE RLS on nine Coach-Athlete tables; found %', mismatch_count;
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

  -- New Coach-Athlete tables are accessible only to the non-login function owner.
  WITH expected(tablename, policyname) AS (
    VALUES
      ('athlete_profiles','athlete_profiles_function_owner_all'),
      ('coach_customer_athlete_mappings','coach_customer_athlete_mappings_function_owner_all'),
      ('athlete_coach_blocks','athlete_coach_blocks_function_owner_all'),
      ('coach_athlete_invitations','coach_athlete_invitations_function_owner_all'),
      ('coach_athlete_relationships','coach_athlete_relationships_function_owner_all'),
      ('coach_athlete_audit_events','coach_athlete_audit_events_function_owner_all'),
      ('operation_idempotency','operation_idempotency_function_owner_all'),
      ('notification_outbox','notification_outbox_function_owner_all')
  ),
  actual AS (
    SELECT tablename, policyname, cmd, roles, qual, with_check
    FROM pg_policies
    WHERE schemaname='public'
      AND tablename IN ('athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
                        'coach_athlete_invitations','coach_athlete_relationships',
                        'coach_athlete_audit_events','operation_idempotency','notification_outbox')
  )
  SELECT count(*) INTO mismatch_count
  FROM expected e
  LEFT JOIN actual a USING (tablename, policyname)
  WHERE a.policyname IS NULL
     OR a.cmd <> 'ALL'
     OR a.roles <> ARRAY['coach_athlete_owner']::name[]
     OR a.qual <> 'true'
     OR a.with_check <> 'true';

  IF mismatch_count <> 0 OR
     (SELECT count(*) FROM pg_policies
      WHERE schemaname='public'
        AND tablename IN ('athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
                          'coach_athlete_invitations','coach_athlete_relationships',
                          'coach_athlete_audit_events','operation_idempotency','notification_outbox')
        AND policyname NOT IN ('notification_outbox_worker_select','notification_outbox_worker_update')) <> 8 THEN
    RAISE EXCEPTION 'FND-03 Coach-Athlete function-owner policy inventory mismatch';
  END IF;

  -- CA-09 policies: email intents are invisible to the worker, and the recipient path is
  -- bound to the current Auth subject even for the RPC owner.
  WITH expected(tablename, policyname, cmd, role_name, qual_pattern, check_pattern) AS (
    VALUES
      ('notification_outbox','notification_outbox_worker_select','SELECT','coach_athlete_worker','channel <> ''email''',NULL),
      ('notification_outbox','notification_outbox_worker_update','UPDATE','coach_athlete_worker','channel <> ''email''','channel <> ''email'''),
      ('in_app_notifications','in_app_notifications_recipient_select','SELECT','coach_athlete_owner','recipient_user_id = .*coach_athlete_auth_context',NULL),
      ('in_app_notifications','in_app_notifications_recipient_mark_read','UPDATE','coach_athlete_owner','recipient_user_id = .*coach_athlete_auth_context','recipient_user_id = .*coach_athlete_auth_context'),
      ('in_app_notifications','in_app_notifications_worker_insert','INSERT','coach_athlete_worker',NULL,'^true$'),
      ('in_app_notifications','in_app_notifications_worker_dedup_select','SELECT','coach_athlete_worker','^true$',NULL)
  )
  SELECT count(*) INTO mismatch_count
  FROM expected e
  LEFT JOIN pg_policies a ON a.schemaname='public' AND a.tablename=e.tablename AND a.policyname=e.policyname
  WHERE a.policyname IS NULL
     OR a.cmd <> e.cmd
     OR a.roles <> ARRAY[e.role_name]::name[]
     OR (e.qual_pattern IS NULL) <> (a.qual IS NULL)
     OR (e.check_pattern IS NULL) <> (a.with_check IS NULL)
     OR a.qual !~ e.qual_pattern
     OR a.with_check !~ e.check_pattern;
  IF mismatch_count <> 0 OR
     (SELECT count(*) FROM pg_policies WHERE schemaname='public' AND tablename='in_app_notifications') <> 4 THEN
    RAISE EXCEPTION 'FND-03 CA-09 worker/recipient policy inventory mismatch';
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

  -- The pinned runtime function catalog is checked after the approved Coach-Athlete
  -- migration deltas. The digest includes application RPC owner/ACL/security state
  -- and platform functions; no platform ACL or function configuration is changed.
  RAISE NOTICE 'FND-03 catalog PASS: effective table privilege matrix, application RLS/policies and Storage policy contract match tracked migrations';
END
$fnd03_catalog$;


DO $fnd03_runtime_acl$
DECLARE
  actual_hash text;
  mismatch_count integer;
  membership_count integer;
  owner_role_name text;
BEGIN
  -- Pin the full Supabase PostgreSQL 17.12 disposable-runtime security catalog
  -- baseline. The digest includes the complete rows emitted by rti-02-catalog.sql.
  -- This detects drift without inventing app-level grants or changing platform ACLs.

  -- PostgreSQL 16+ automatically records a bootstrap-superuser-granted,
  -- ADMIN-only membership when a CREATEROLE role creates a new role. Keep the
  -- pre-existing catalog baseline unchanged and assert this one platform-defined
  -- row per dedicated function-owner role separately rather than weakening the
  -- baseline or hiding arbitrary grants.
  FOREACH owner_role_name IN ARRAY ARRAY['coach_athlete_owner','coach_athlete_worker'] LOOP
    SELECT count(*) INTO membership_count
    FROM pg_auth_members m
    JOIN pg_roles parent ON parent.oid=m.roleid
    WHERE parent.rolname=owner_role_name;
    IF membership_count <> 1 THEN
      RAISE EXCEPTION 'FND-03 expected exactly one implicit membership for %; found %', owner_role_name, membership_count;
    END IF;

    SELECT count(*) INTO membership_count
    FROM pg_auth_members m
    JOIN pg_roles parent ON parent.oid=m.roleid
    JOIN pg_roles member ON member.oid=m.member
    JOIN pg_roles grantor ON grantor.oid=m.grantor
    WHERE parent.rolname=owner_role_name
      AND member.rolname='postgres'
      AND m.grantor=10
      AND grantor.rolsuper
      AND m.admin_option IS TRUE
      AND m.inherit_option IS FALSE
      AND m.set_option IS FALSE;
    IF membership_count <> 1 THEN
      RAISE EXCEPTION 'FND-03 implicit postgres membership for % has unexpected grantor/options', owner_role_name;
    END IF;

    SELECT count(*) INTO membership_count
    FROM pg_auth_members m
    JOIN pg_roles member ON member.oid=m.member
    WHERE member.rolname=owner_role_name;
    IF membership_count <> 0 THEN
      RAISE EXCEPTION 'FND-03 % must not inherit or SET any other role; found % memberships', owner_role_name, membership_count;
    END IF;

    SELECT count(*) INTO mismatch_count
    FROM pg_roles candidate
    JOIN pg_roles target ON target.rolname=owner_role_name
    WHERE candidate.oid <> target.oid
      AND NOT candidate.rolsuper
      AND (
        pg_has_role(candidate.rolname, target.rolname, 'USAGE')
        OR pg_has_role(candidate.rolname, target.rolname, 'SET')
      );
    IF mismatch_count <> 0 THEN
      RAISE EXCEPTION 'FND-03 non-superuser roles have USAGE or SET capability on %: % roles', owner_role_name, mismatch_count;
    END IF;
  END LOOP;

  SELECT encode(extensions.digest(convert_to(
    COALESCE(string_agg(
      'role_membership|' || parent.rolname || '|' || member.rolname
      || '|admin=' || m.admin_option || '|inherit=' || m.inherit_option
      || '|set=' || m.set_option, E'\n' ORDER BY parent.rolname, member.rolname
    ), '') || E'\n', 'UTF8'), 'sha256'), 'hex')
  INTO actual_hash
  FROM pg_auth_members m
  JOIN pg_roles parent ON parent.oid=m.roleid
  JOIN pg_roles member ON member.oid=m.member
  WHERE parent.rolname NOT IN ('coach_athlete_owner','coach_athlete_worker')
    AND member.rolname NOT IN ('coach_athlete_owner','coach_athlete_worker');
  IF actual_hash <> '304ffd36c04a1873ba4c705264c703f84908682e806a9be0100a2d9b8b67db14' THEN
    RAISE EXCEPTION 'FND-03 pre-existing role-membership catalog baseline mismatch: %', actual_hash;
  END IF;

  SELECT encode(extensions.digest(convert_to(
    COALESCE(string_agg(
      'schema_acl|' || n.nspname || '|' || COALESCE(grantee.rolname, 'PUBLIC')
      || '|' || acl.privilege_type || '|grantable=' || acl.is_grantable,
      E'\n' ORDER BY n.nspname, COALESCE(grantee.rolname, 'PUBLIC'), acl.privilege_type
    ), '') || E'\n', 'UTF8'), 'sha256'), 'hex')
  INTO actual_hash
  FROM pg_namespace n
  CROSS JOIN LATERAL aclexplode(COALESCE(n.nspacl, acldefault('n', n.nspowner))) acl
  LEFT JOIN pg_roles grantee ON grantee.oid=acl.grantee
  WHERE n.nspname NOT LIKE 'pg_%' AND n.nspname <> 'information_schema';
  IF actual_hash <> '088d2925ce5ff11d8cac0e8fa4982ee64369f9baa83ad009a98f54a1d18d3a47' THEN
    RAISE EXCEPTION 'FND-03 schema ACL catalog baseline mismatch: %', actual_hash;
  END IF;

  SELECT encode(extensions.digest(convert_to(
    COALESCE(string_agg(
      'default_acl|' || owner_role.rolname || '|schema=' || COALESCE(ns.nspname, '*')
      || '|object_type=' || d.defaclobjtype::text || '|grantee=' || COALESCE(grantee.rolname, 'PUBLIC')
      || '|' || acl.privilege_type || '|grantable=' || acl.is_grantable,
      E'\n' ORDER BY owner_role.rolname, COALESCE(ns.nspname, '*'), d.defaclobjtype,
        COALESCE(grantee.rolname, 'PUBLIC'), acl.privilege_type
    ), '') || E'\n', 'UTF8'), 'sha256'), 'hex')
  INTO actual_hash
  FROM pg_default_acl d
  JOIN pg_roles owner_role ON owner_role.oid=d.defaclrole
  LEFT JOIN pg_namespace ns ON ns.oid=d.defaclnamespace
  CROSS JOIN LATERAL aclexplode(d.defaclacl) acl
  LEFT JOIN pg_roles grantee ON grantee.oid=acl.grantee;
  IF actual_hash <> '6435f6b1e8d1c981c71adebd868d74842a821aaa91d7326f6ebc41556805edc1' THEN
    RAISE EXCEPTION 'FND-03 default-privilege catalog baseline mismatch: %', actual_hash;
  END IF;

  SELECT encode(extensions.digest(convert_to(
    COALESCE(string_agg(
      'function_acl|' || n.nspname || '|' || p.proname || '|'
      || pg_get_function_identity_arguments(p.oid) || '|owner=' || owner_role.rolname
      || '|secdef=' || p.prosecdef || '|volatility=' || p.provolatile::text
      || '|config=' || COALESCE(array_to_string(p.proconfig, ','), '')
      || '|grantee=' || COALESCE(grantee.rolname, 'PUBLIC')
      || '|' || acl.privilege_type || '|grantable=' || acl.is_grantable,
      E'\n' ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid),
        COALESCE(grantee.rolname, 'PUBLIC'), acl.privilege_type
    ), '') || E'\n', 'UTF8'), 'sha256'), 'hex')
  INTO actual_hash
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  JOIN pg_roles owner_role ON owner_role.oid=p.proowner
  CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
  LEFT JOIN pg_roles grantee ON grantee.oid=acl.grantee
  WHERE n.nspname IN ('public', 'storage', 'auth', 'extensions');
  -- Baseline 3118d475... plus exactly two rows for the postgres-owned
  -- coach_athlete_generate_delivery_token() helper (SECURITY DEFINER,
  -- search_path=pg_catalog, EXECUTE only postgres and coach_athlete_owner) added by
  -- the RPC protected-schema fix; every other function row is unchanged.
  -- CA-09 (20261229120000) then adds exactly 28 rows for its 17 functions to
  -- a4fabc1a...: no earlier row is changed or removed.
  IF actual_hash <> '5f71c967cf326db9b0e82b29f63d325c2582562425af27177cae2538ed7abc37' THEN
    RAISE EXCEPTION 'FND-03 function ACL/security catalog baseline mismatch: %', actual_hash;
  END IF;

  -- The pinned runtime currently has three SECURITY DEFINER Storage routines.
  -- Require their owner and fixed pg_catalog search_path; all remaining routine
  -- owner/ACL/config properties are covered by the complete catalog digest above.
  SELECT count(*) INTO mismatch_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  JOIN pg_roles owner_role ON owner_role.oid=p.proowner
  WHERE n.nspname IN ('public', 'storage', 'auth', 'extensions')
    AND p.prosecdef;
  IF mismatch_count <> 28 THEN
    RAISE EXCEPTION 'FND-03 expected three platform, seven internal helper, thirteen user-facing and five worker SECURITY DEFINER routines; found %', mismatch_count;
  END IF;

  SELECT count(*) INTO mismatch_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  JOIN pg_roles owner_role ON owner_role.oid=p.proowner
  WHERE n.nspname IN ('public', 'storage', 'auth', 'extensions')
    AND p.prosecdef
    AND NOT (
      (owner_role.rolname = 'supabase_storage_admin'
       AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=pg_catalog'])
      OR
      (owner_role.rolname = 'postgres'
       AND p.proname IN ('coach_athlete_auth_context',
                         'coach_athlete_lock_customer',
                         'coach_athlete_encrypt_delivery_secret',
                         'coach_athlete_generate_delivery_token',
                         'coach_athlete_resolve_verified_auth_user')
       AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=pg_catalog'])
      OR
      (owner_role.rolname = 'coach_athlete_owner'
       AND p.proname IN ('create_coach_athlete_invitation',
                         'list_my_coach_invitations',
                         'list_my_invitation_inbox',
                         'resend_coach_athlete_invitation',
                         'revoke_coach_athlete_invitation',
                         'reject_coach_athlete_invitation',
                         'block_coach',
                         'accept_coach_athlete_invitation',
                         'archive_coach_customer_athlete_mapping',
                         'reactivate_coach_customer_athlete_mapping',
                         'list_my_in_app_notifications',
                         'mark_my_in_app_notification_read',
                         'open_my_in_app_notification',
                         'coach_athlete_expire_due_invitations',
                         'coach_athlete_resolve_notification_recipient')
       AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=pg_catalog'])
      OR
      (owner_role.rolname = 'coach_athlete_worker'
       AND p.proname IN ('claim_notification_outbox',
                         'deliver_notification_outbox',
                         'retry_notification_outbox',
                         'fail_notification_outbox',
                         'sweep_expired_coach_athlete_invitations')
       AND COALESCE(p.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=pg_catalog'])
    );
  IF mismatch_count <> 0 THEN
    RAISE EXCEPTION 'FND-03 SECURITY DEFINER owner/search_path safety mismatch: % routines', mismatch_count;
  END IF;

  SELECT count(*) INTO mismatch_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public'
    AND p.prosecdef
    AND p.proname IN ('coach_athlete_auth_context',
                      'coach_athlete_lock_customer',
                      'coach_athlete_encrypt_delivery_secret',
                      'coach_athlete_generate_delivery_token',
                      'coach_athlete_resolve_verified_auth_user');
  IF mismatch_count <> 5 THEN
    RAISE EXCEPTION 'FND-03 expected exactly five postgres-owned Coach-Athlete security helpers; found %', mismatch_count;
  END IF;

  SELECT count(*) INTO mismatch_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  JOIN pg_roles owner_role ON owner_role.oid=p.proowner
  WHERE n.nspname='public'
    AND p.prosecdef
    AND owner_role.rolname='coach_athlete_owner'
    AND p.proname IN ('create_coach_athlete_invitation',
                      'list_my_coach_invitations',
                      'list_my_invitation_inbox',
                      'resend_coach_athlete_invitation',
                      'revoke_coach_athlete_invitation',
                      'reject_coach_athlete_invitation',
                      'block_coach',
                      'accept_coach_athlete_invitation',
                      'archive_coach_customer_athlete_mapping',
                      'reactivate_coach_customer_athlete_mapping');
  IF mismatch_count <> 10 THEN
    RAISE EXCEPTION 'FND-03 expected exactly ten function-owner Coach-Athlete RPCs; found %', mismatch_count;
  END IF;

  -- CA-09 EXECUTE boundary: the server credential reaches only the five worker RPCs, clients
  -- reach only the three recipient RPCs, and the two groups never overlap.
  SELECT count(*) INTO mismatch_count
  FROM pg_proc p
  JOIN pg_roles owner_role ON owner_role.oid=p.proowner
  WHERE p.pronamespace='public'::regnamespace
    AND owner_role.rolname IN ('coach_athlete_owner','coach_athlete_worker')
    AND (has_function_privilege('anon', p.oid, 'EXECUTE')
         OR has_function_privilege('service_role', p.oid, 'EXECUTE')
            <> (owner_role.rolname='coach_athlete_worker' AND p.prosecdef)
         OR (owner_role.rolname='coach_athlete_worker'
             AND has_function_privilege('authenticated', p.oid, 'EXECUTE')));
  IF mismatch_count <> 0 THEN
    RAISE EXCEPTION 'FND-03 CA-09 function EXECUTE boundary mismatch: % routines', mismatch_count;
  END IF;

  RAISE NOTICE 'FND-03 runtime ACL PASS: role memberships, schema ACLs, default privileges, function ACLs and SECURITY DEFINER search_path match pinned runtime baseline';
END
$fnd03_runtime_acl$;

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
  SELECT count(*) INTO n FROM public.coach_entities WHERE id IN ('fnd03-a','fnd03-b');
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated A coach-entity isolation failed: %', n; END IF;
END
$fnd03_role_a$;


-- Exercise authenticated write policies, including cross-user negative cases.
INSERT INTO public.coach_entities (user_id, type, id, payload)
VALUES ('00000000-0000-4000-8000-0000000000a1','customer','fnd03-a-write','{"fixture":"fnd03-write"}');

DO $fnd03_write_a$
DECLARE
  denied boolean := false;
  affected integer;
BEGIN
  BEGIN
    INSERT INTO public.coach_entities (user_id, type, id, payload)
    VALUES ('00000000-0000-4000-8000-0000000000b2','customer','fnd03-a-forbidden','{"fixture":"fnd03-write"}');
  EXCEPTION WHEN insufficient_privilege THEN
    denied := true;
  END;
  IF NOT denied THEN
    RAISE EXCEPTION 'FND-03 authenticated A inserted a coach entity for user B';
  END IF;

  UPDATE public.coach_entities SET payload='{"fixture":"fnd03-cross-update"}'::jsonb
  WHERE user_id='00000000-0000-4000-8000-0000000000b2' AND id='fnd03-b';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN
    RAISE EXCEPTION 'FND-03 authenticated A updated user B coach entity';
  END IF;

  UPDATE public.coach_entities SET payload='{"fixture":"fnd03-own-update"}'::jsonb
  WHERE user_id='00000000-0000-4000-8000-0000000000a1' AND id='fnd03-a-write';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 1 THEN
    RAISE EXCEPTION 'FND-03 authenticated A could not update own coach entity: %', affected;
  END IF;

  DELETE FROM public.coach_entities
  WHERE user_id='00000000-0000-4000-8000-0000000000b2' AND id='fnd03-b';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN
    RAISE EXCEPTION 'FND-03 authenticated A deleted user B coach entity';
  END IF;

  DELETE FROM public.coach_entities
  WHERE user_id='00000000-0000-4000-8000-0000000000a1' AND id='fnd03-a-write';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 1 THEN
    RAISE EXCEPTION 'FND-03 authenticated A could not delete own coach entity: %', affected;
  END IF;
END
$fnd03_write_a$;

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
  SELECT count(*) INTO n FROM public.coach_entities WHERE id IN ('fnd03-a','fnd03-b');
  IF n <> 1 THEN RAISE EXCEPTION 'FND-03 authenticated B coach-entity isolation failed: %', n; END IF;
END
$fnd03_role_b$;

RESET ROLE;
ROLLBACK;

SELECT 'FND-03 PASS: migration-derived grants, RLS policy catalog and two-user effective-role isolation probes passed; all fixtures rolled back' AS result;
