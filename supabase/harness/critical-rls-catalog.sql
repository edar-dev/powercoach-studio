-- Stable catalog snapshot for Critical RLS baseline-to-target comparison.
-- Diagnostic dump only. Does not modify schema or data.

SELECT 'table|' || n.nspname || '|' || c.relname
  || '|owner=' || pg_get_userbyid(c.relowner)
  || '|rls=' || c.relrowsecurity
  || '|force=' || c.relforcerowsecurity
  || '|acl=' || COALESCE(c.relacl::text, '')
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
ORDER BY 1;

SELECT 'column|' || table_name || '|' || column_name
  || '|' || data_type
  || '|nullable=' || is_nullable
  || '|default=' || COALESCE(column_default, '')
FROM information_schema.columns
WHERE table_schema = 'public'
ORDER BY 1;

SELECT 'constraint|' || conrelid::regclass::text || '|' || conname
  || '|' || pg_get_constraintdef(oid)
FROM pg_constraint
WHERE connamespace = 'public'::regnamespace
ORDER BY 1;

SELECT 'index|' || schemaname || '|' || tablename || '|' || indexname || '|' || indexdef
FROM pg_indexes
WHERE schemaname = 'public'
ORDER BY 1;

SELECT 'policy|' || schemaname || '|' || tablename || '|' || policyname
  || '|cmd=' || cmd
  || '|roles=' || roles::text
  || '|qual=' || COALESCE(qual, '')
  || '|check=' || COALESCE(with_check, '')
FROM pg_policies
WHERE schemaname = 'public'
ORDER BY 1;

SELECT 'trigger|' || event_object_schema || '|' || event_object_table
  || '|' || trigger_name
  || '|' || action_timing
  || '|' || event_manipulation
  || '|' || action_statement
FROM information_schema.triggers
WHERE event_object_schema = 'public'
ORDER BY 1;

SELECT 'function|' || n.nspname || '|' || p.proname
  || '|' || pg_get_function_identity_arguments(p.oid)
  || '|owner=' || pg_get_userbyid(p.proowner)
  || '|secdef=' || p.prosecdef
  || '|acl=' || COALESCE(p.proacl::text, '')
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
ORDER BY 1;

SELECT 'grant|' || table_schema || '|' || table_name || '|' || grantee || '|' || privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
ORDER BY 1;
