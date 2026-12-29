# Coach–Athlete hosted compatibility assessment and runbook

**Status:** hosted compatibility is **not proven**. No hosted database was accessed.  
**Date:** 2026-12-28

Classifications:
- **Verified from repository** — read from tracked files.
- **Verified in disposable runtime** — observed on the local pinned stack.
- **Documented external prerequisite** — required by existing documentation; provisioning or confirmation happens outside this workstream.
- **Not verifiable without hosted access** — requires a separately authorized inspection.

## 1. Assessment

| Area | Finding | Classification |
|---|---|---|
| Migration executor | `20261225120000` creates `coach_athlete_owner` and requires CREATEROLE. Later migrations grant `coach_athlete_owner` to the current user, temporarily grant CREATE on `public`, transfer ownership and revoke both. The four protected helpers are explicitly owned by `postgres`. | Verified from repository |
| Local executor | Local `postgres` is not superuser; it has CREATEROLE and BYPASSRLS. It retains admin membership in `coach_athlete_owner`, with inherit and set disabled after migration. | Verified in disposable runtime |
| Hosted executor | Whether hosted migrations run as `postgres`, and whether that role can create and administer `coach_athlete_owner`, is unknown. A pre-existing `coach_athlete_owner` would be altered by the migration. | Not verifiable without hosted access |
| Helper ownership | `coach_athlete_auth_context()`, `coach_athlete_lock_customer(uuid,text)`, `coach_athlete_encrypt_delivery_secret(text)` and `coach_athlete_generate_delivery_token()` are SECURITY DEFINER, owned by `postgres`, use `search_path=pg_catalog`, and are executable only by `coach_athlete_owner` (and their owner). | Verified from repository; Verified in disposable runtime |
| Application owner | `coach_athlete_owner` is NOLOGIN NOBYPASSRLS and has no USAGE on `auth`, `extensions` or `vault`, and no CREATE on `public`. Migrations fail if this differs. | Verified from repository; Verified in disposable runtime |
| Auth privileges | Local `auth` is owned by `supabase_admin`. `postgres` has USAGE on `auth`, SELECT on `auth.users` and EXECUTE on `auth.uid()`. Because `auth.users` has RLS enabled, the helper also depends on `postgres` bypassing that RLS. | Verified in disposable runtime |
| Extensions | Local `pgcrypto` 1.3 is in `extensions`. Helpers call `extensions.gen_random_bytes` and `extensions.pgp_sym_encrypt`. The tracked migrations do not create these extensions. Historical hosted inventory records `pgcrypto` 1.3. | Verified from repository; Verified in disposable runtime |
| Vault | Local `vault` is owned by `supabase_admin`; `postgres` can read `vault.decrypted_secrets`. Local `supabase_vault` is 0.3.2; the historical hosted inventory records 0.3.1. | Verified in disposable runtime; documented external prerequisite |
| Hosted privileges | Current hosted ownership, grants, default privileges and extension schemas are unknown. | Not verifiable without hosted access |
| Customer locking | `coach_athlete_lock_customer` locks `public.coach_entities` as `postgres`. Local `coach_entities` is owned by `postgres`, and `postgres` has BYPASSRLS. | Verified in disposable runtime |
| Vault secret | `coach_athlete_outbox_v1` is not created by migrations. The harness creates a synthetic secret after replay. Without it, invitation creation fails with `dependency_unavailable`. Production secret provisioning and retention of the active key version are separate prerequisites. | Verified from repository; documented external prerequisite |
| Hosted secret existence | Existence, uniqueness and rotation state of the hosted secret are unknown. | Not verifiable without hosted access |
| Runtime versions | Local: PostgreSQL 17.12, Supabase image 17.12.0.009, CLI 3.7.0. Historical hosted inventory: PostgreSQL 17.6.1.063. | Verified in disposable runtime; documented external prerequisite |
| Migration replay | 14 tracked migrations are replayed twice from an empty local database. The historical hosted ledger differs: the `access_waitlist` entry is an accepted historical exception, and hosted contains normalized legacy tables absent from tracked migrations. | Verified from repository; Verified in disposable runtime; documented external prerequisite |
| Incremental hosted migration | A clean local replay does not prove that the seven Coach–Athlete migrations apply cleanly to the existing hosted schema and data. | Not verifiable without hosted access |
| GoTrue | The RPC contract depends on `auth.uid()`, `auth.users.id`, `auth.users.email` and `auth.users.email_confirmed_at`, and on PostgREST forwarding verified JWTs. Local GoTrue is v2.199.0. | Verified from repository; Verified in disposable runtime |
| Hosted Auth settings | Hosted confirmation, signup, JWT signing keys, expiry, hooks and PostgREST exposed schemas are unknown. The default local service auto-confirms email; verification tests use a second local instance with confirmation required. | Not verifiable without hosted access |
| Logout (D-09 residual risk) | Logout invalidates the GoTrue session and refresh token. An already issued access JWT remains usable by PostgREST until expiration. Local GOTRUE-08 observed PostgREST HTTP 200 after logout. Hosted JWT lifetime and session settings are unknown. Authentication behavior was not changed. | Verified in disposable runtime; Not verifiable without hosted access |
| Delivery | CA-09 adds the in-app consumer, inbox and worker Edge Function (`coach-athlete-outbox.md`). The function is not deployed and no scheduler exists; both need separate authorization. Hosted `statement_timeout` for the API role and hosted Edge runtime limits must be checked against the 45 s worker timeout. Invitation email remains a separate producer channel (CA-26). | Verified in disposable runtime; Not verifiable without hosted access |
| API exposure | The thirteen user-facing RPCs and the five worker RPCs must be in a schema exposed by PostgREST (`public`). Internal helpers must remain non-executable by client roles. | Verified from repository; Verified in disposable runtime |

## 2. Offline preparation

1. Check out the reviewed commit and record its full SHA.
2. Run the local harness with the pinned runtime:
   ```bash
   RUNNER_TEMP=/tmp/rti02-runner RTI02_EVIDENCE_DIR=/tmp/rti02-evidence \
     SUPABASE_TELEMETRY_DISABLED=1 bash scripts/rti-02/run-harness.sh
   ```
3. Retain `runtime-manifest.json`, `replay-1.sha256`, `replay-2.sha256`, `catalog-diff.txt` and `suite-results.json`.
4. Compare the tracked migration list with the documented CA-01 ledger in `coach-athlete-ca01-migration-ledger-reconciliation-runbook.md`. Do not treat a clean local replay as proof of hosted ledger parity.
5. Confirm the external consumers of the three Critical RLS tables and resolve the outbox decision in `coach-athlete-outbox.md`.

## 3. Future read-only hosted inspection

This section is a plan only. It requires separate written authorization naming the target project. Use a read-only connection and a read-only transaction. Do not run the local harness against a hosted database.

```sql
BEGIN TRANSACTION READ ONLY;

SELECT current_user, session_user, current_setting('server_version');

SELECT rolname, rolsuper, rolcreaterole, rolbypassrls, rolcanlogin
FROM pg_roles
WHERE rolname IN ('postgres','coach_athlete_owner','anon','authenticated','service_role');

SELECT nspname, pg_get_userbyid(nspowner) AS owner
FROM pg_namespace
WHERE nspname IN ('public','auth','extensions','vault');

SELECT r.rolname, s.schema_name,
       has_schema_privilege(r.rolname, s.schema_name, 'USAGE') AS has_usage
FROM (VALUES ('postgres'),('coach_athlete_owner'),('anon'),('authenticated')) r(rolname)
CROSS JOIN (VALUES ('public'),('auth'),('extensions'),('vault')) s(schema_name);

SELECT e.extname, e.extversion, n.nspname
FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace
WHERE e.extname IN ('pgcrypto','supabase_vault');

SELECT has_table_privilege('postgres','auth.users','SELECT') AS auth_users_select,
       has_function_privilege('postgres','auth.uid()','EXECUTE') AS auth_uid_execute,
       has_table_privilege('postgres','vault.decrypted_secrets','SELECT') AS vault_select;

SELECT version, name FROM supabase_migrations.schema_migrations ORDER BY version;

SELECT c.relname, pg_get_userbyid(c.relowner) AS owner,
       c.relrowsecurity, c.relforcerowsecurity, c.relacl
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN ('coach_entities','custom_exercises','audit_events','idempotency_records',
                    'customer_exercise_records','notification_outbox','in_app_notifications');

SELECT schemaname, tablename, policyname, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('coach_entities','custom_exercises','audit_events','idempotency_records');

ROLLBACK;
```

Some queries refer to objects that may not exist before migration. Run them separately and record missing objects.

After an authorized deployment, also compare function owners, `prosecdef`, `proconfig` and EXECUTE privileges for the Coach–Athlete functions with the local catalog.

Have the authorized operator confirm, without exporting secret values:
- exactly one Vault secret named `coach_athlete_outbox_v1` exists or is planned before enabling invitations;
- hosted email confirmation is enabled;
- JWT signing and PostgREST schema exposure are compatible with the local tests;
- no unknown consumer depends on the three Critical RLS tables.

## 4. Stop conditions

Stop and record the discrepancy if any of these occur:
- the migration executor cannot create or administer `coach_athlete_owner`, or cannot assign helper ownership to `postgres`;
- `postgres` lacks any required Auth, extensions or Vault privilege;
- `coach_athlete_owner` would gain access to protected schemas;
- the hosted migration ledger contains unexplained differences;
- the Vault secret is missing or duplicated;
- hosted Auth settings allow unverified identities to be treated as verified;
- the D-09 residual risk is still open: an access JWT issued before logout remains usable by PostgREST until it expires;
- Critical RLS consumer confirmation is missing.

Provisioning, migration and deployment each require their own authorization. This runbook performs no remote operation.
EOF