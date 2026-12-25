-- RTI-02 catalog fingerprint query. Read-only. No application row payloads.
-- Output is deterministic text for SHA-256 comparison across clean replays.

\pset tuples_only on
\pset format unaligned
\pset footer off

SELECT 'server_version=' || current_setting('server_version');
SELECT 'server_version_num=' || current_setting('server_version_num');
SELECT 'current_database=' || current_database();

SELECT 'extension|' || extname || '|' || extversion
FROM pg_extension
ORDER BY extname;

SELECT 'schema|' || nspname
FROM pg_namespace
WHERE nspname NOT LIKE 'pg_%'
  AND nspname <> 'information_schema'
ORDER BY nspname;

SELECT 'relation|' || n.nspname || '|' || c.relname || '|' || c.relkind::text || '|rls=' || c.relrowsecurity || '|force=' || c.relforcerowsecurity
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('public', 'storage', 'supabase_migrations')
  AND c.relkind IN ('r', 'v', 'm', 'p')
ORDER BY n.nspname, c.relname, c.relkind;

SELECT 'column|' || table_schema || '|' || table_name || '|' || column_name || '|' || data_type || '|' || is_nullable || '|' || COALESCE(column_default, '')
FROM information_schema.columns
WHERE table_schema IN ('public', 'storage', 'supabase_migrations')
ORDER BY table_schema, table_name, ordinal_position;

SELECT 'constraint|' || n.nspname || '|' || t.relname || '|' || c.conname || '|' || c.contype::text || '|' || pg_get_constraintdef(c.oid)
FROM pg_constraint c
JOIN pg_class t ON t.oid = c.conrelid
JOIN pg_namespace n ON n.oid = t.relnamespace
WHERE n.nspname IN ('public', 'storage', 'supabase_migrations')
ORDER BY n.nspname, t.relname, c.conname;

SELECT 'index|' || schemaname || '|' || tablename || '|' || indexname || '|' || indexdef
FROM pg_indexes
WHERE schemaname IN ('public', 'storage', 'supabase_migrations')
ORDER BY schemaname, tablename, indexname;

SELECT 'policy|' || schemaname || '|' || tablename || '|' || policyname || '|' || permissive || '|' || COALESCE(roles::text, '') || '|' || cmd || '|' || COALESCE(qual, '') || '|' || COALESCE(with_check, '')
FROM pg_policies
WHERE schemaname IN ('public', 'storage')
ORDER BY schemaname, tablename, policyname;

SELECT 'grant|' || table_schema || '|' || table_name || '|' || grantee || '|' || privilege_type
FROM information_schema.role_table_grants
WHERE table_schema IN ('public', 'storage', 'supabase_migrations')
ORDER BY table_schema, table_name, grantee, privilege_type;

SELECT 'function|' || n.nspname || '|' || p.proname || '|' || pg_get_function_identity_arguments(p.oid) || '|owner=' || pg_get_userbyid(p.proowner) || '|secdef=' || p.prosecdef || '|volatile=' || p.provolatile::text
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public', 'storage')
ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid);

SELECT 'trigger|' || n.nspname || '|' || c.relname || '|' || t.tgname
FROM pg_trigger t
JOIN pg_class c ON c.oid = t.tgrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE NOT t.tgisinternal
  AND n.nspname IN ('public', 'storage', 'auth')
ORDER BY n.nspname, c.relname, t.tgname;

SELECT 'bucket|' || id || '|public=' || public
FROM storage.buckets
ORDER BY id;

SELECT 'ledger|' || version || '|' || COALESCE(name, '')
FROM supabase_migrations.schema_migrations
ORDER BY version;

SELECT 'coach_entities_pk|' || pg_get_constraintdef(oid)
FROM pg_constraint
WHERE conrelid = 'public.coach_entities'::regclass
  AND contype = 'p';


-- Role memberships: role graph and delegation options (PostgreSQL 16+ catalog).
SELECT 'role_membership|' || parent.rolname || '|' || member.rolname
  || '|admin=' || m.admin_option || '|inherit=' || m.inherit_option
  || '|set=' || m.set_option
FROM pg_auth_members m
JOIN pg_roles parent ON parent.oid = m.roleid
JOIN pg_roles member ON member.oid = m.member
ORDER BY parent.rolname, member.rolname;

-- Schema ACLs, including explicit PUBLIC grants.
SELECT 'schema_acl|' || n.nspname || '|' || COALESCE(grantee.rolname, 'PUBLIC')
  || '|' || acl.privilege_type || '|grantable=' || acl.is_grantable
FROM pg_namespace n
CROSS JOIN LATERAL aclexplode(COALESCE(n.nspacl, acldefault('n', n.nspowner))) acl
LEFT JOIN pg_roles grantee ON grantee.oid = acl.grantee
WHERE n.nspname NOT LIKE 'pg_%'
  AND n.nspname <> 'information_schema'
ORDER BY n.nspname, COALESCE(grantee.rolname, 'PUBLIC'), acl.privilege_type;

-- Default privileges are scoped by owner and optionally schema.
SELECT 'default_acl|' || owner_role.rolname || '|schema=' || COALESCE(ns.nspname, '*')
  || '|object_type=' || d.defaclobjtype::text || '|grantee=' || COALESCE(grantee.rolname, 'PUBLIC')
  || '|' || acl.privilege_type || '|grantable=' || acl.is_grantable
FROM pg_default_acl d
JOIN pg_roles owner_role ON owner_role.oid = d.defaclrole
LEFT JOIN pg_namespace ns ON ns.oid = d.defaclnamespace
CROSS JOIN LATERAL aclexplode(d.defaclacl) acl
LEFT JOIN pg_roles grantee ON grantee.oid = acl.grantee
ORDER BY owner_role.rolname, COALESCE(ns.nspname, '*'), d.defaclobjtype,
         COALESCE(grantee.rolname, 'PUBLIC'), acl.privilege_type;

-- Function EXECUTE and other function ACLs, ownership and security properties.
SELECT 'function_acl|' || n.nspname || '|' || p.proname || '|'
  || pg_get_function_identity_arguments(p.oid) || '|owner=' || owner_role.rolname
  || '|secdef=' || p.prosecdef || '|volatility=' || p.provolatile::text
  || '|config=' || COALESCE(array_to_string(p.proconfig, ','), '')
  || '|grantee=' || COALESCE(grantee.rolname, 'PUBLIC')
  || '|' || acl.privilege_type || '|grantable=' || acl.is_grantable
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
JOIN pg_roles owner_role ON owner_role.oid = p.proowner
CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
LEFT JOIN pg_roles grantee ON grantee.oid = acl.grantee
WHERE n.nspname IN ('public', 'storage', 'auth', 'extensions')
ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid),
         COALESCE(grantee.rolname, 'PUBLIC'), acl.privilege_type;

-- Sequence identity/configuration and ACLs; sequences are included even when
-- they are owned by platform extensions rather than application migrations.
SELECT 'sequence|' || n.nspname || '|' || c.relname || '|owner=' || owner_role.rolname
  || '|type=' || format_type(s.seqtypid, NULL) || '|start=' || s.seqstart
  || '|increment=' || s.seqincrement || '|min=' || s.seqmin
  || '|max=' || s.seqmax || '|cache=' || s.seqcache || '|cycle=' || s.seqcycle
  || '|grantee=' || COALESCE(grantee.rolname, 'PUBLIC')
  || '|' || acl.privilege_type || '|grantable=' || acl.is_grantable
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_sequence s ON s.seqrelid = c.oid
JOIN pg_roles owner_role ON owner_role.oid = c.relowner
CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl, acldefault('s', c.relowner))) acl
LEFT JOIN pg_roles grantee ON grantee.oid = acl.grantee
WHERE n.nspname IN ('public', 'storage', 'auth', 'extensions')
  AND c.relkind = 'S'
ORDER BY n.nspname, c.relname, COALESCE(grantee.rolname, 'PUBLIC'),
         acl.privilege_type;
