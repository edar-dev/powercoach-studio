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
