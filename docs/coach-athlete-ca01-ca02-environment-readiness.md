# CA-01 / CA-02 — Repository, Remote Supabase and Environment Readiness Assessment

**Assessment date:** 2026-12-18  
**Repository:** edar-dev/powercoach-studio  
**Branch reviewed:** feature/coach-athlete-schema-draft  
**PR:** #347  
**Supabase project:** `owtkzvphhapjdfibmebl` (Supabase display name: `gym-blog`)  
**Environment:** Project Owner confirmed this is the intended PowerCoach Studio project.  
**Assessment type:** Repository inspection + authorized read-only remote catalog inspection.  
**Status:** CA-01 remote inventory performed; parity/drift and security findings remain unresolved. CA-02 remains open.

## 1. Executive result

The repository project reference and the connected Supabase project reference match. The project is healthy, in `eu-central-1`, and runs PostgreSQL 17.6.1.063 (PostgreSQL major 17).

The remote database does **not** exactly match the tracked migration ledger:
- Repository contains seven timestamped SQL migrations.
- Supabase migration history contains six entries.
- The repository's `access_waitlist` migration is not present in the remote migration history, although the remote `public.access_waitlist` table exists.
- The remote `coach_entities_customer_maximal` migration is recorded under timestamp `20261020122505`, while the tracked file is timestamped `20261020085353`. The resulting CHECK constraint does include `customerMaximal`, so the schema effect is present but migration identity differs.
- Additional public tables coexist with the tracked migration-managed model. Their provenance is not established by the seven tracked files.

**CA-01 is not passed.** The read-only remote inventory has been performed, but deterministic parity cannot be declared while migration identity, untracked schema objects and overlapping persistence models remain unresolved.

**Critical security finding:** Supabase Security Advisor reports three Critical RLS-disabled public tables. `public.custom_exercises` contains 60 rows and the `anon` and `authenticated` roles have broad table privileges. `public.audit_events` and `public.idempotency_records` have the same RLS/grant condition and were empty at inspection time. No remediation was performed.

**CA-02 is not passed.** No pinned disposable Supabase/PostgreSQL runtime, reset procedure or clean migration replay has been established or run.

## 2. Repository-side inventory

### 2.1 Supabase configuration

- Configuration file: `supabase/config.toml`.
- Project reference: `owtkzvphhapjdfibmebl`.
- The same reference is present in the configured Supabase URL in `.env.example`.
- The connected Supabase project has the same reference but is displayed as `gym-blog`. The Project Owner confirmed the reference is the intended PowerCoach Studio target; the display-name discrepancy remains a naming/administrative inconsistency.
- Config declares Auth site/redirect URLs, API enabled, Storage vector disabled, and Edge Function JWT settings.
- Config does not declare `[db]` / `major_version`, local database ports, seed configuration, migration schema settings or a CLI version.
- No service-role credential was found in the inspected tracked configuration. The publishable/anon client key in `.env.example` is not a service-role secret and is intentionally not reproduced.

### 2.2 Tracked SQL migrations

Seven files are present under `supabase/migrations`:

| Timestamp | File | Scope |
|---|---|---|
| 2026-07-09 14:30 | `20260709143000_billing_entitlements.sql` | Billing entitlement table, RLS and write restrictions |
| 2026-07-16 22:00 | `20260716220000_billing_entitlements_billing_details.sql` | Billing cadence/price/currency columns |
| 2026-07-19 22:00 | `20260719220000_invite_promo_codes.sql` | Promo codes, redemptions, coupon requests and entitlement source |
| 2026-08-08 22:00 | `20260808220000_user_backups_storage.sql` | Private `user-backups` bucket and owner-folder Storage policies |
| 2026-10-03 20:00 | `20261003200000_coach_entities.sql` | Owner-scoped `public.coach_entities`, JSONB payload, RLS and authenticated CRUD grants |
| 2026-10-12 12:00 | `20261012120000_access_waitlist.sql` | Access waitlist, generated normalized email, no client grants |
| 2026-10-20 08:53:53 | `20261020085353_coach_entities_customer_maximal.sql` | Adds `customerMaximal` to entity type check |

This is a repository-side list only. It does not prove that these seven migrations are the complete, applied or ordered remote migration history.

### 2.3 Existing Customer persistence and deletion implications

The tracked migration `20261003200000_coach_entities.sql` defines:
- `public.coach_entities` primary key: `(user_id, type, id)`;
- Customer as a permitted `type` value;
- Customer content stored in `payload jsonb`;
- `deleted boolean not null default false` for soft deletion;
- Authenticated owner-scoped SELECT/INSERT/UPDATE/DELETE grants and RLS policies.

The migration supports the app's soft-delete convention but does not make hard deletion impossible at database permission level. The owner-scoped policy permits an owner to hard-delete their own row. This is material to PD-UX-06: Pending invitation Customer context must survive Customer hard deletion long enough for acceptance to atomically invalidate the relevant Pending invitation group. A cascading FK from invitation to Customer would violate that behavior.

The Customer identity in this model is a text `id` scoped by owner and type, not a standalone UUID Customer table. Any future relational mapping design must account for the actual composite key and cannot assume a Customer UUID FK unless the Project Owner explicitly chooses a different source-of-truth model.

### 2.4 Existing tests and automation

- Only one file exists under `supabase/tests`: `coach_entities_rls.sql`.
- Its SQL assertions are entirely commented examples/manual instructions. It is not an executable pgTAP or automated test suite.
- The checklist describes two authenticated users and anon access, but contains no automated setup/assertion harness.
- The inspected `.github/workflows` directory contains Flutter CI, screenshot QA, PR labeling, privacy pages, uptime and Vercel deployment workflows. No Supabase migration replay, local Supabase stack, SQL lint, pgTAP or PostgreSQL concurrency workflow was found.
- Flutter CI does not provision PostgreSQL/Supabase and does not execute `supabase/tests`.
- README pins Flutter 3.35.6, but no equivalent Supabase CLI or PostgreSQL major version pin was found in the inspected root/config/workflow files.
- No tracked Docker Compose/local Supabase runtime manifest was present in the repository root inventory.

## 3. Remote Supabase inventory

### 3.1 Project/runtime identity

| Item | Observed value |
|---|---|
| Project ref | `owtkzvphhapjdfibmebl` |
| Supabase display name | `gym-blog` |
| Status | `ACTIVE_HEALTHY` |
| Region | `eu-central-1` |
| PostgreSQL version | `17.6.1.063` |
| PostgreSQL major | 17 |

The Project Owner confirmed this project ref is the correct PowerCoach Studio target. No database or project setting was changed.

### 3.2 Remote migration history

Supabase reports these six migration records:

| Remote version | Name | Repository comparison |
|---|---|---|
| `20260709143000` | `billing_entitlements` | Exact tracked timestamp |
| `20260716220000` | `billing_entitlements_billing_details` | Exact tracked timestamp |
| `20260719220000` | `invite_promo_codes` | Exact tracked timestamp |
| `20260808220000` | `user_backups_storage` | Exact tracked timestamp |
| `20261003200000` | `coach_entities` | Exact tracked timestamp |
| `20261020122505` | `coach_entities_customer_maximal` | Name matches; timestamp differs from tracked `20261020085353` |

**Ledger discrepancy A — access waitlist:** `20261012120000_access_waitlist.sql` is tracked locally but absent from the six remote migration-history records. The remote `public.access_waitlist` table exists with the expected broad column shape and ownerless client access restrictions. This indicates schema presence without a matching recorded migration entry; it does not establish how the object was created.

**Ledger discrepancy B — customerMaximal:** the remote migration version differs from the tracked filename timestamp. The current remote `coach_entities_type_check` includes `customerMaximal`, so the intended constraint effect is present. The migration history still needs reconciliation; do not rename, replay or reapply either migration during this assessment.

The remote `public.__EFMigrationsHistory` table exists but contains zero rows. It is not evidence that the remote objects were created by a complete EF migration history.

### 3.3 Public schema inventory

Eighteen public tables were observed:

`__EFMigrationsHistory`, `access_waitlist`, `audit_events`, `billing_entitlements`, `coach_entities`, `coach_favorites`, `coupon_requests`, `custom_exercises`, `customer_exercise_records`, `customer_measurements`, `customers`, `exercise_blocks`, `idempotency_records`, `plan_templates`, `profiles`, `promo_codes`, `promo_redemptions`, `workout_plans`.

No Coach–Athlete-specific normalized tables or invitation/relationship/mapping RPCs were found in the inspected public schema/function inventory. This is consistent with the slice still being design-only; it is not evidence of a failed deployment.

### 3.4 Overlapping persistence models — material architecture finding

The remote database contains both the tracked JSONB entity model and additional normalized tables with live rows. Aggregate row counts were read without selecting record contents:

| Persistence surface | Exact rows observed |
|---|---:|
| `coach_entities` type `customer`, not deleted | 2 |
| `coach_entities` type `customExercise`, not deleted | 571 |
| `coach_entities` type `customExercise`, deleted | 798 |
| `coach_entities` type `measurement`, not deleted | 1 |
| `coach_entities` type `workoutPlan`, not deleted | 2 |
| `coach_entities` type `workoutPlan`, deleted | 1 |
| `public.customers` | 2 |
| `public.workout_plans` | 7 |
| `public.customer_measurements` | 3 |
| `public.customer_exercise_records` | 2 |
| `public.custom_exercises` | 60 |

The remote database therefore contains two overlapping persistence representations for Customer, workout plan, measurement and exercise-related domains. The counts do not prove row-level duplication or equivalence; no record payloads or personal data were read.

This invalidates any assumption that the remote environment contains only the seven migration-defined tables or only `coach_entities` as a Coach data surface. Before physical Coach–Athlete mapping design or data migration planning, the Project Owner must establish:
1. which model is authoritative for each domain today;
2. whether the normalized tables are legacy, active, transitional or independently used;
3. how Customer identity maps between UUID `public.customers.id` and composite/text `coach_entities(user_id,type,id)`;
4. whether the same logical records exist in both stores and how conflicts are resolved;
5. which tables/functions remain in scope for the Coach–Athlete MVP and which must remain untouched.

Do not infer a migration or consolidation strategy from aggregate counts.

### 3.5 Coach entity schema and security

Remote `public.coach_entities` columns:
- `user_id uuid not null`
- `type text not null`
- `id text not null`
- `scope_id text not null default ''`
- `payload jsonb not null`
- `updated_at timestamptz not null`
- `deleted boolean not null default false`

Primary key: `(user_id,type,id)`. The type CHECK includes `customer`, `workoutPlan`, `measurement`, `customExercise`, `customerNote` and `customerMaximal`.

RLS is enabled. Four policies restrict SELECT/INSERT/UPDATE/DELETE to `authenticated` where `user_id = auth.uid()`. Authenticated has CRUD grants; anon has no table grant. This matches the intended owner-only access model. The remote owner DELETE policy still permits hard deletion of an owner's row.

### 3.6 Critical RLS/grant findings

Supabase Security Advisor reports three Critical `rls_disabled_in_public` findings:

| Table | RLS | anon privileges | authenticated privileges | Exact rows at inspection |
|---|---|---|---|---:|
| `public.custom_exercises` | Disabled | SELECT, INSERT, UPDATE, DELETE | SELECT, INSERT, UPDATE, DELETE | 60 |
| `public.audit_events` | Disabled | SELECT, INSERT, UPDATE, DELETE | SELECT, INSERT, UPDATE, DELETE | 0 |
| `public.idempotency_records` | Disabled | SELECT, INSERT, UPDATE, DELETE | SELECT, INSERT, UPDATE, DELETE | 0 |

The `public` schema is USAGE-accessible to anon and authenticated roles. For these three tables RLS is disabled, so there is no row policy restricting the broad SQL privileges. Supabase's linter independently marks all three findings Critical.

**Impact assessment:**
- `custom_exercises` has 60 existing rows. The catalog state permits anonymous API-role access and mutation; this is a confirmed security configuration defect and potential exposure/tampering risk.
- `audit_events` and `idempotency_records` were empty at inspection time, but the same grants/RLS configuration would apply if rows are later inserted.
- No row contents were selected, and no unauthenticated HTTP exploit test was performed.
- Remediation is intentionally not performed in this read-only inventory. The Project Owner must authorize a separate, carefully scoped security correction after checking app dependencies and the intended owner-isolation contract.

Other role-grant observations:
- `coach_entities` has no anon table grant and is owner-filtered by RLS.
- `access_waitlist` and `promo_codes` have RLS enabled, no policies, and no anon/authenticated table grants in the observed catalog. This is consistent with server-only access.
- Several legacy tables have broad anon/authenticated table grants but RLS enabled with owner predicates using `auth.uid() = user_id`; their effective access depends on the policies. Do not equate the existence of a grant alone with unrestricted row visibility.
- `__EFMigrationsHistory` has a deny-all RLS policy, although anon/authenticated table grants are present.

### 3.7 SQL functions and triggers

Two public SQL functions were observed:
- `public.handle_new_user()`: SECURITY DEFINER, owned by postgres, trigger-returning function that inserts a `profiles` row from new Auth user metadata.
- `public.handle_updated_at()`: non-SECURITY-DEFINER trigger function.

Five `updated_at` triggers were observed on `customer_exercise_records`, `customer_measurements`, `customers`, `profiles` and `workout_plans`.

Supabase Security Advisor reports a Warning because `public.handle_new_user()` is executable by anon and authenticated via the exposed RPC schema while marked SECURITY DEFINER. This function's intended trigger-only use and API exposure must be reviewed; no grant was changed. No Coach–Athlete SQL RPC was observed.

### 3.8 Edge Functions

Seven active Edge Functions were listed:

| Function | JWT verification | Assessment note |
|---|---:|---|
| `stripe-webhook` | false | Public webhook endpoint; source verifies Stripe signature |
| `request-coupon` | true | Authenticated request |
| `redeem-promo-code` | true | Authenticated redemption |
| `create-portal-session` | true | Authenticated billing portal |
| `create-checkout-session` | true | Authenticated checkout |
| `request-access` | false | Public waitlist form; source performs input validation and email-based rate check |
| `get-entitlement` | true | Authenticated entitlement read |

The two `verify_jwt=false` functions have distinct expected public-entry reasons in their source/configuration: Stripe signature verification for the webhook and a public pre-auth waitlist form. Their unauthenticated configuration is not, by itself, classified as a defect in this report.

No Coach–Athlete invitation, acceptance, mapping or relationship Edge Function was observed.

### 3.9 Storage

- One bucket exists: `user-backups`.
- Bucket is private (`public=false`).
- No file-size limit or MIME allowlist is configured at bucket metadata level.
- Six Storage objects existed at inspection time; object contents were not read.
- Four `storage.objects` policies restrict SELECT/INSERT/UPDATE/DELETE to authenticated users whose first path folder equals `auth.uid()`, and whose bucket is `user-backups`.
- This matches the tracked backup migration's owner-folder convention.
- No publication-media bucket was observed, consistent with media being deferred from MVP.

### 3.10 Installed extensions

Installed extensions observed: `hypopg 1.4.1`, `index_advisor 0.2.0`, `pg_stat_statements 1.11`, `pgcrypto 1.3`, `plpgsql 1.0`, `supabase_vault 0.3.1`, `uuid-ossp 1.1`.

The Supabase extension listing also exposes many available-but-not-installed extensions; those are not treated as installed dependencies.

### 3.11 Supabase Security Advisor and database linter

The current advisor run reports:
- **Critical (3):** RLS disabled on `audit_events`, `custom_exercises`, `idempotency_records`.
- **Warning (1):** anon can execute SECURITY DEFINER `public.handle_new_user()`.
- **Warning (2 Auth):** insufficient MFA options; leaked-password protection disabled.
- **Warning (19 performance):** RLS policies re-evaluate `auth.uid()`/current settings per row; candidate optimization is `(select auth.uid())`.
- **Info (2):** RLS enabled with no policies on `access_waitlist` and `promo_codes`; this aligns with their observed lack of client grants.
- **Info (1):** unindexed FK `billing_entitlements.promo_code_id`.
- **Info (27):** unused-index findings. Usage depends on workload and observation window; do not drop indexes based only on this advisor output.

Auth settings and index definitions were not changed.

## 4. Documentation inconsistency requiring correction

The README's Architecture section currently says Supabase is used for authentication only. That statement conflicts with:
- `public.coach_entities` as cloud source of truth for Coach business entities;
- billing entitlements and promo/waitlist tables;
- private user-backup Storage;
- deployed billing/access Edge Functions;
- `AGENTS.md` descriptions of remote Coach entity writes.

The remote inventory confirms that Supabase is not Auth-only. It also reveals a second normalized Coach data representation. Correcting README wording requires a deliberate architecture statement that explains both current persistence surfaces and their status. Do not silently rewrite the README or assume which store is authoritative.

## 5. CA-01 evidence register

| Evidence item | Repository evidence | Remote evidence | Status |
|---|---|---|---|
| Project reference | Config and env URL agree | Confirmed same project ref; display name differs | Complete |
| Migration files/history | Seven tracked migrations; `customerMaximal` filename aligned to proven remote identity | Six remote records; only `access_waitlist` lacks a ledger row | One bounded ledger-only decision remains |
| Tables/columns/constraints | Tracked migration SQL | Public catalog, columns, PK/FK/checks and indexes inventoried | Inventory complete; provenance unresolved |
| Grants and RLS | Migration intent visible | Role grants, RLS flags and policies inventoried | Inventory complete; 3 Critical findings |
| SQL functions/triggers | Repository SQL reviewed | Two public functions and five updated_at triggers observed | Inventory complete; SECURITY DEFINER warning |
| Edge Functions | Eight local directories | Seven active remote functions inventoried; JWT flags reviewed | Inventory complete; source/config parity not certified |
| Storage | user-backups migration intent | Private bucket, six objects and owner-folder policies observed | Inventory complete |
| Extensions | Not pinned in repo | Seven installed extensions identified | Inventory complete |
| Data/persistence surfaces | JSONB Coach entity model tracked | Normalized and JSONB models coexist and both contain rows | Source-of-truth unresolved |
| Drift | No repo-only proof possible | Migration-ledger and schema-model discrepancies recorded | Open |

**CA-01 status: OPEN — remote inventory performed, parity not established.** Closure requires a deterministic reconciliation of migration identity, schema object provenance, dual persistence sources and the three Critical security findings. This report does not apply or recommend blind migration replay.

## 6. CA-02 readiness register

| Requirement | Evidence observed | Status |
|---|---|---|
| Supabase CLI version pinned | None found | Open |
| PostgreSQL major version pinned | Remote major 17; repository/local runtime pin absent | Open |
| Local Supabase runtime manifest | None found | Open |
| Reproducible reset/seed procedure | None found | Open |
| Clean migration replay | Not executed | Open |
| Automated RLS/pgTAP tests | No executable Supabase test suite found | Open |
| Independent-session concurrency harness | None found | Open |
| CI migration/test job | None found | Open |

CA-02 closure requires the Project Owner to approve a disposable environment strategy, pin the Supabase CLI and PostgreSQL versions, provide a repeatable reset procedure, replay every approved migration from an empty database, and run executable SQL/RLS/concurrency tests. A production database must not be used as the disposable test target. Remote PostgreSQL 17 is evidence for the current target version, not approval of a local pin.

## 7. Required decisions and next sequence

### Immediate security decision

The three Critical RLS findings require a separate remediation task. Before any change:
1. Inspect application call sites and intended access model for `custom_exercises`, `audit_events` and `idempotency_records`.
2. Determine which table should be owner-scoped, server-only or retired.
3. Design least-privilege grants and RLS policies, including negative anon and cross-user tests.
4. Review the SECURITY DEFINER warning for `handle_new_user()` and restrict RPC execution to intended trigger-only behavior if appropriate.
5. Apply only after an explicit authorization for the selected remote environment and a tested rollback/recovery plan.

No remediation is authorized by this report.

### Architecture/data-source decision

Before CA-03/CA-04 physical schema or data migration design:
1. Establish current source of truth for each domain across `coach_entities` and normalized tables.
2. Trace the app's active read/write paths for Customer, workout plans, measurements and custom exercises.
3. Define identity correlation and conflict policy without assuming IDs or payloads are equivalent.
4. Preserve existing rows and owner isolation; no data consolidation or destructive cleanup by inference.

### Recommended order

1. Project Owner reviews the Critical security findings and authorizes a separate remediation scope, or explicitly records why remediation is deferred.
2. Reconcile remote migration ledger with tracked migration files without reapplying anything.
3. Establish provenance and source-of-truth status for normalized versus JSONB Coach data.
4. Resolve README architecture wording against the now-confirmed remote architecture.
5. Pin Supabase CLI and PostgreSQL 17 for a disposable local runtime, subject to CLI compatibility.
6. Implement a repeatable reset and clean replay only in the disposable environment.
7. Replace the commented RLS checklist with executable assertions and add independent-session concurrency tests for the invite-first contract.
8. Revisit CA-03/CA-04 physical schema only after the above evidence is recorded.

## 8. Access and safety boundary

- Project Owner confirmed the connected project reference.
- All remote database operations in this assessment were read-only catalog queries or metadata reads.
- No row contents, profile details, customer details, Auth secrets, publishable keys, service-role keys or Storage object contents were retrieved into this report.
- No DDL/DML, migration apply, database branch creation, project setting mutation, Auth setting change, Storage mutation, Edge Function deployment, production data change or application implementation was performed.
- The three Critical findings are documented, not remediated.
- PR #347 must remain Open, Draft and unmerged.
- This report is evidence for preparation and risk disposition; it is not an implementation authorization, migration baseline or release approval.


## 9. Critical RLS remediation contract — 2026-12-18

The detailed implementation contract is now recorded in **docs/supabase-critical-rls-remediation-plan.md**. This section supplements §3.6 and supersedes the earlier statement in §7 that the target access model for the three affected tables had not yet been assessed.

### Confirmed table-specific findings

| Table | RLS | API role grants | Additional evidence |
|---|---|---|---|
| `custom_exercises` | Disabled | anon/authenticated have all table privileges | 60 rows, all with non-null `user_id`, one distinct owner; parent self-FK and `customer_exercise_records` FK |
| `audit_events` | Disabled | anon/authenticated have all table privileges | 0 rows; nullable `user_id`; no FK, trigger or policy |
| `idempotency_records` | Disabled | anon/authenticated have all table privileges | 0 rows; unique `(user_id,client_key,scope)`; no FK, trigger or policy |

The broad ACL includes TRUNCATE, REFERENCES, TRIGGER and MAINTAIN in addition to CRUD. Existing `service_role` full privileges are present and must be preserved. No grants were observed for the PostgreSQL PUBLIC pseudo-role.

### Current repository compatibility assessment

The current Flutter `CustomExerciseRepository` uses `OfflineRepositorySupport` and `CoachEntitiesRemote`; the remote table used by this code path is `public.coach_entities`, not normalized `public.custom_exercises`. The current `coach_entities` contract remains authenticated owner-scoped CRUD. The current repository and tracked Edge Functions inspected for this assessment contain no call sites for `audit_events` or `idempotency_records`. The normalized tables' external provenance and any deployed external backend consumers remain unknown.

### Target remediation design

- `custom_exercises`: enable RLS; revoke all from PUBLIC and anon; grant authenticated only SELECT/INSERT/UPDATE/DELETE; add an authenticated owner policy with both USING and WITH CHECK on `(select auth.uid()) = user_id`. Preserve existing data, FKs, indexes and service-role access. This retains a potential legacy authenticated-owner CRUD contract while closing anonymous access.
- `audit_events` and `idempotency_records`: enable RLS, revoke all table privileges from PUBLIC/anon/authenticated, add no client policies, preserve service-role and postgres-owner access. Before deployment, verify any external backend uses a trusted server-side credential/connection; migrate it first if it currently relies on API-role table access.
- Do not disable RLS or restore broad client grants as rollback. If compatibility fails, adjust the narrow owner/server policy while keeping RLS enabled.

### Readiness

The migration shape, acceptance criteria, catalog assertions, two-user RLS matrix, data-preservation checks, deployment gates and safe recovery rules are specified in **docs/supabase-critical-rls-remediation-plan.md**.

The remediation contract is **READY FOR IMPLEMENTATION IN A PINNED DISPOSABLE ENVIRONMENT**. Production apply remains blocked by:
1. CA-01 migration-ledger reconciliation and target schema preflight;
2. CA-02 pinned local Supabase CLI/PostgreSQL 17 runtime, clean replay and executable RLS tests;
3. confirmation that external backends do not depend on anon/authenticated access to the two operational tables;
4. separate explicit production authorization.

No migration or test file was created, and no remote grant, policy, RLS setting, row or project setting was modified.


## 10. CA-01 migration ledger reconciliation runbook — 2026-12-18

The procedural reconciliation contract is now defined in **`docs/coach-athlete-ca01-migration-ledger-reconciliation-runbook.md`**.

The runbook covers:
- immutable comparison of seven tracked migration files against six remote ledger records;
- the missing `access_waitlist` ledger entry and the `coach_entities_customer_maximal` timestamp mismatch;
- exact catalog/provenance evidence required before any ledger-only repair;
- conditional dispositions that never replay historical migration SQL merely to repair ledger identity;
- a separate domain-by-domain investigation for JSONB `coach_entities` and normalized Coach persistence;
- explicit stop conditions, authorization boundary and CA-01 acceptance criteria.

**CA-01 status remains OPEN.** This closes the procedural/design gap only. No migration repair, remote DDL/DML, schema push, data consolidation or production mutation was performed. If reliable provenance cannot be established, the discrepancy must remain an explicit historical exception rather than being silently normalized.

## 11. CA-02 disposable runtime and verification contract — 2026-12-18

The environment and test design is now defined in **`docs/coach-athlete-ca02-disposable-runtime-verification-contract.md`**.

The contract specifies:
- PostgreSQL major 17 compatibility;
- exact Supabase CLI pin selection and verification, without guessing a CLI release before checking current compatibility;
- Docker/local-only isolation and production-target safety guards;
- deterministic clean migration replay and repeatability checks;
- pgTAP/catalog/RLS test suites plus a separate independent-session concurrency harness;
- Critical RLS regression coverage and Coach–Athlete acceptance/atomicity/race scenarios;
- CI workflow requirements, synthetic fixtures, secret/logging controls and implementation work packages.

**CA-02 status remains OPEN.** The runtime, config changes, migration replay, executable tests and CI workflow have not been created or run. The two runbooks are implementation-ready specifications, not evidence that the underlying gates have passed.


## 12. CA-01 read-only migration provenance follow-up — 2026-12-18

The CA-01 runbook has been updated with direct evidence from the remote migration history and catalog.

### Migration identity

- The remote `coach_entities_customer_maximal` record is `20261020122505`, with `created_by = a non-null creator identity` and one stored SQL statement.
- Its operative DDL matches the tracked migration and the current remote `coach_entities_type_check`.
- The source commit `f5e21917c4272ebdc2c0251a106f6c332f96fc6b` was created at `2026-10-20T12:24:53Z`, consistent with the remote ledger timestamp 12 seconds later.
- The repository migration file has been renamed from `20261020085353_...` to `20261020122505_coach_entities_customer_maximal.sql`; its SQL body is unchanged. The data-catalog and Dart row-contract references were updated. This prevents a future CLI from treating the same logical migration as an unmatched local pending version.

### Waitlist ledger discrepancy

- The full remote `supabase_migrations.schema_migrations` history and stored statement arrays contain no `access_waitlist` statement and no `20261012120000` version.
- Git commit `6bab414ed257f525367fd299c008b5e67a2408f3` contains the tracked migration and its application context.
- Remote catalog evidence matches the migration's columns, generated email normalization expression, PK, status CHECK, both indexes, RLS state, absence of policies and client grants, and trusted server access.
- The exact remote execution channel/time remains unknown. The catalog parity does not prove whether the table was created by SQL Editor or another out-of-band operation.

**Disposition:** do not replay the waitlist SQL. A ledger-only mark-as-applied is the only repair candidate, and remains blocked until exact CLI semantics are tested in the CA-02 disposable environment and the Project Owner separately authorizes that exact production ledger operation. An explicitly accepted historical exception is the alternative.

### Updated status

- Five migrations: exact version/name matches.
- Customer maximal: remote identity established and repository filename aligned.
- Access waitlist: catalog parity established; missing ledger row remains pending a bounded decision.
- JSONB/normalized persistence provenance remains a separate unresolved architecture question.
- Critical RLS remediation remains separate and unapplied.

All follow-up Supabase operations were SELECT-only. No migration repair/apply, DDL/DML, push, reset, deployment or production mutation was performed. CA-01 remains OPEN pending the waitlist ledger disposition and the agreed scope boundary for persistence provenance.


## 13. CA-02 CLI v3 compatibility preflight — 2026-12-18

The CA-02 verification contract now records the current Supabase CLI compatibility findings.

- Latest stable release verified: Supabase CLI v3.7.0 (2026-12-17). This is a candidate pin only; v3.8.0 beta and v4.0.0 prerelease are excluded from the baseline.
- PostgreSQL major remains 17.
- Repository config is currently supabase/config.toml and has no legacy [inbucket] section. However, the CLI v3 breaking-change notice identifies config.jsonc as the new configuration format. The existing config cannot be presumed compatible with v3.7.0.
- Before adopting the pin, validate the existing TOML and effective Auth redirect, API, Storage vector and Edge Function JWT settings in a disposable local stack. JSONC conversion is optional. Do not push config to any linked project.
- CLI v3 changes local/remote command targeting. All destructive test commands must explicitly target local and verify loopback identity. Never use db reset --linked or a hosted target in CA-02.
- The official migration-repair reference says mark-as-applied inserts a migration-history row without executing migration SQL. It describes remote repair and requires a linked project; no local target or --db-url override is documented. Local synthetic fixtures can validate ledger-only semantics, but end-to-end CLI validation needs a separately approved throwaway hosted project.
- If repair is remote-only, validate ledger-only semantics against a synthetic disposable database and require a separately approved throwaway hosted project for end-to-end CLI testing. No hosted project/branch or cost is authorized by this assessment.

No config conversion, CLI installation, Docker startup, database reset/replay, test execution, project/branch creation or remote mutation occurred. See **docs/coach-athlete-ca02-disposable-runtime-verification-contract.md §12** for the detailed test protocol.

**CA-02 remains OPEN.** CLI v3.7.0 is a candidate pin, config compatibility and exact repair target semantics remain unverified, and the disposable runtime has not been created.


## 14. CA-02 execution-host preflight — 2026-12-18

The current execution host does not provide a Supabase CLI executable, Docker CLI/daemon or a mounted PowerCoach repository checkout. Consequently no local stack, PostgreSQL 17 image, reset/replay, pgTAP suite, concurrency test or CI run could be performed. These checks are recorded as **Not run / environment blocked**, not as failures.

The current official Supabase CLI documentation confirms the distinction:
- `supabase db reset` is local by default and destructively recreates the local DB from migrations.
- `supabase migration repair [version] --status applied` inserts a remote migration-history record without executing SQL and requires a linked project.
- `supabase migration list` compares local migration timestamps with remote ledger timestamps.

The candidate command for `access_waitlist` is `supabase migration repair 20261012120000 --status applied`, but it has not been run. The remote-target operation remains separately gated. A local synthetic ledger fixture can test row-only semantics; exact hosted CLI targeting requires an approved throwaway hosted Supabase project.

Official docs: [db reset](https://supabase.com/docs/reference/cli/supabase-db-reset), [migration repair](https://supabase.com/docs/reference/cli/supabase-migration-repair), [migration list](https://supabase.com/docs/reference/cli/supabase-migration-list), [local workflow](https://supabase.com/docs/guides/local-development/cli-workflows).

**CA-02 remains OPEN.** The next prerequisite is access to a Docker-compatible development environment with the repository checkout and selected CLI, or explicit approval for an isolated hosted test target. No production mutation or hosted resource creation was performed.

## 15. CA-02 constrained-environment disposition — 2026-12-18

The Project Owner confirmed that neither a Docker-capable development host with a repository checkout nor a disposable hosted Supabase project/branch is available. The preparation handover must therefore be completed without either facility; no infrastructure or cost is to be assumed.

- **Preparation:** complete. The CA-02 runtime/test contract is documented and handed over for implementation planning.
- **Execution:** not run / blocked. The current execution host cannot run Supabase CLI or Docker and has no repository checkout. No migration replay, pgTAP, catalog, RLS or concurrency evidence exists.
- **Implementation gate:** database implementation may use the CA-02 contract as its verification specification, but database changes remain unverified and must not be accepted/released until mandatory suites have been run in a suitable authorized environment.
- **CLI:** v3.7.0 remains a candidate, not an adopted pin.
- **Waitlist ledger:** the missing `20261012120000` history row remains a separate CA-01 decision. Historical exception versus separately authorized ledger-only production repair remains unresolved. Do not replay the migration SQL or run repair against production without explicit authorization.

This supersedes prior wording that obtaining a Docker host or disposable hosted project is required to finish the preparation documentation. It does not waive runtime verification as a database change acceptance gate.

No runtime, CLI, project, branch, migration, test, workflow or remote database change was created or executed.

## 16. Project Owner decision — `access_waitlist` accepted historical exception — 2026-12-18

The Project Owner explicitly selected the historical-exception path for the missing remote migration-history row `20261012120000`.

- The remote `public.access_waitlist` catalog matches the tracked migration's intended post-state, but the complete inspected remote migration history contains no matching ledger row or stored SQL.
- The original execution channel remains unknown. Catalog parity is not represented as provenance proof.
- **Disposition:** accept and retain the missing ledger row as a documented historical exception for the bounded Coach–Athlete preparation scope.
- **Prohibited under this decision:** no production `migration repair`, `db push`, replay, DDL/DML or other mutation to backfill the row. Do not rewrite/delete the tracked historical migration to simulate parity.
- The migration-ledger discrepancy is **closed by accepted exception**, not by exact ledger parity or remote repair.

This decision closes only the waitlist ledger disposition. The JSONB/normalized persistence provenance investigation, Critical RLS remediation findings, CA-02 runtime evidence, Auth canonicalization and physical schema/RPC validation remain separate gates. No remote command or database mutation was executed.

## 17. Repository-side Coach persistence consumer review — 2026-12-18

A review of tracked repository files was performed to narrow the JSONB-versus-normalized persistence question.

**Confirmed repository evidence**
- `AGENTS.md` and `docs/data-catalog.md` declare `public.coach_entities` as cloud source of truth and Drift as a per-user cache.
- `lib/core/remote/coach_entities_remote.dart` targets only `coach_entities` for entity list/upsert/soft-delete.
- `lib/core/sync/offline_repository_support.dart` implements remote-first writes and cache replacement from the `coach_entities` pull.
- The inspected Customer, measurement, maximal, workout-plan, note and custom-exercise repositories use `CoachEntitiesRemote` through `OfflineRepositorySupport`.
- The tracked SQL migration directory contains no CREATE/ALTER migration for the remote normalized tables `customers`, `workout_plans`, `customer_measurements`, `customer_exercise_records` or `custom_exercises`.

**Not established**
- Whether deployed Edge Functions, SQL functions, scheduled jobs, reporting/BI tools, legacy app versions or third-party clients consume the normalized tables.
- The origin/owner of those tables and rows, or equivalence between normalized rows and JSONB payloads.

**Disposition**
- Treat `coach_entities` as the confirmed current Flutter persistence path for the inspected entities.
- Preserve all normalized tables and data. Do not delete, consolidate, migrate or infer equivalence.
- Keep normalized persistence provenance and external-consumer inventory open.
- Do not change normalized-table grants/RLS until external consumers and the required role matrix are confirmed. The three Critical RLS findings remain open pending consumer analysis and executable security evidence.

This repository review narrows but does not close CA-01's broader persistence/security investigation. It does not involve remote database queries or mutations.

## 18. CA-02 GitHub Actions execution route — 2026-12-18

The current execution host still has no local Supabase CLI, Docker daemon or mounted repository checkout. However, the repository already has GitHub Actions enabled and uses `ubuntu-latest` for Flutter CI. The repository is public; GitHub documents standard hosted runners for public repositories as free and unlimited. Supabase officially supports starting its local stack and running database tests from GitHub Actions.

**Current disposition (2026-12-25):** the RTI-02 local-only GitHub Actions workflow, Supabase CLI 3.7.0 pin, PostgreSQL 17 configuration, exact replay of all seven tracked migrations, deterministic catalog fingerprints, Storage RLS/bucket/policy checks and redacted evidence/teardown are implemented and verified. The workflow does not yet execute the full CA-02 catalog, grants/RLS, Critical RLS, Coach–Athlete acceptance or concurrency suites. See `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md` §16 for the authoritative work-package status.

No production secrets, `supabase link`, remote flags, hosted project or production mutation are required. The accepted `access_waitlist` historical exception removes the need for a hosted migration-repair test.

CA-02 is **partially verified, not closed**. RTI-02 proves the bounded runtime/replay/Storage baseline only; all unimplemented suites remain Not Run. See `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md` §16.

## 17. Bounded Coach–Athlete CA-01/CA-02 disposition — 2026-12-18

This section supersedes earlier CA-01 status summaries in §§1, 5–7 and 10–16 where they imply that the accepted waitlist ledger decision remains open or that normalized-table provenance must block the bounded identity/mapping slice.

### CA-01 — bounded slice disposition

- The Project Owner accepted the missing remote `20261012120000` `access_waitlist` migration-history row as a permanent historical exception for this bounded scope.
- Do not execute `supabase migration repair`, `db push`, SQL replay or any other production ledger/schema mutation for this exception.
- The remote catalog matches the tracked migration's intended post-state, but original execution channel/provenance remains unknown. Exact migration-ledger parity is explicitly not claimed.
- The repository migration identity for `coach_entities_customer_maximal` is aligned to the observed remote version `20261020122505`; the SQL body was preserved.
- The inspected Flutter Customer path uses `public.coach_entities`; the bounded slice uses its composite owner/type/text identity and preserves the existing table, policies and grants.
- Normalized Coach tables, their provenance/external consumers and the three Critical RLS findings remain separate investigations/remediation packages. They are not dependencies of this slice only because the slice is explicitly prohibited from touching them.

**CA-01 disposition:** closed for the bounded Coach–Athlete identity/mapping preparation scope with the accepted historical exception and non-interference boundary. This does not certify full remote schema parity or close the broader repository security/architecture inventory.

### CA-02 — runtime disposition

The dedicated GitHub Actions local-only execution route is implemented for the RTI-02 baseline: CLI 3.7.0, PostgreSQL 17, exact seven-migration replay, deterministic catalog fingerprint, Storage RLS/bucket/policy checks, local-only guard, redacted evidence and teardown all passed. Full CA-02 test suites remain incomplete.

**CA-02 disposition:** partially verified. The RTI-02 baseline is passed; broad catalog/grants/RLS, Critical RLS, Coach–Athlete schema/acceptance, and contract-level concurrency suites remain Not Run. Full CA-02 closure and database-change acceptance remain blocked until the applicable suites pass with retained evidence.

### Current gate matrix

| Gate | Bounded-slice status | What it blocks |
|---|---|---|
| CA-01 accepted exception + Customer source boundary | Closed for this slice | No remaining ledger decision; no normalized-table mutation permitted |
| Normalized-table provenance | Open, separate | Any future work that reads/writes/consolidates those tables |
| Critical RLS remediation | Open, separate | Production use of affected legacy tables; not this slice's new tables if isolated |
| CA-02 runtime | Partially verified | Full CA-02 closure and acceptance/deployment of executable DB changes remain blocked |
| Auth email verification semantics | Not run | Enabling verified invitation acceptance |
| Vault/pgcrypto encrypted delivery | Not run | Enabling durable same-token email delivery |
| D-05/D-07/D-09/D-10 | External/operational | Only their affected deletion, operations, email and rollout capabilities |

The authoritative physical and task-level handover is `docs/coach-athlete-ca03-ca04-rti-implementation-package.md`. This environment report records evidence and gate boundaries; it does not authorize implementation, migration, CI workflow creation or remote Supabase mutation.

## 18. CA-02 staged verification sequence — Project Owner approved 2026-12-25

The Project Owner approved the three-gate sequencing model recorded in `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md` §16.4. This resolves the dependency-order ambiguity without changing or waiving the CA-02 Definition of Done.

1. **CA-02 Foundation gate:** complete the pinned disposable runtime, local-only safety, exact migration replay and deterministic baseline verification. RTI-02 satisfies the implemented portion; the ENV-01 image-identity/runtime-manifest and ENV-04 general catalog/grants/RLS gaps remain open.
2. **Implementation-linked verification:** after separately authorized CA-03/CA-04 and Critical RLS implementation changes exist, author and execute the corresponding schema-specific acceptance, security, transaction and concurrency suites against the disposable database. Test design that does not assume unapproved physical schema decisions may be prepared earlier.
3. **CA-02 Final closure:** close CA-02 only after every mandatory §11 acceptance criterion has passing, retained evidence.

The approval is limited to sequencing. It does not authorize application/schema/RPC implementation, Critical RLS remediation, hosted Supabase operations, deployment, or any production mutation. CA-02 remains OPEN; all Not Run suites and their evidence requirements remain mandatory.

## 19. CA-02 work-package decomposition — 2026-12-25

The CA-02 contract §16.6–§16.8 now decomposes the approved three-gate sequence into explicit preparation and verification work packages:

- **Foundation:** FND-01 runtime identity manifest; FND-02 general catalog assertions; FND-03 general grants/RLS/function-security assertions; FND-04 CI orchestration, skipped-suite failure and evidence retention.
- **CA-03/CA-04 implementation-linked verification:** CA34-T01 through CA34-T06 cover schema/catalog, Auth and Customer preconditions, invitation/block commands, acceptance/atomicity, independent-session concurrency, and CI/evidence traceability.
- **Critical RLS implementation-linked verification:** RLS-T01 through RLS-T04 cover external-consumer inventory, three-table target-state tests, current `coach_entities` regression and rollout/evidence review.
- **Final closure:** all mandatory CA-02 §11 Definition of Done criteria remain required; no partial gate or design document can substitute for execution evidence.

**Current status:** Foundation remains PARTIALLY VERIFIED. CA-03/CA-04 test execution depends on separately authorized implementation artifacts and unresolved runtime/product preconditions. Critical RLS remains dependent on external-consumer confirmation and separately authorized implementation. CA-02 Final closure remains OPEN.

This is documentation and planning only. No application code, migration, SQL test, workflow, hosted Supabase resource, remote database, grant, policy or deployment was changed or executed.


## 20. Scenario-level verification matrix handoff — 2026-12-25

The detailed scenario-level test design is maintained in `docs/ca02-ca34-critical-rls-verification-matrices.md`.

It now specifies:
- FND-01–FND-04: runtime manifest, catalog/replay, grants/RLS/function security, and CI/evidence.
- CA34-T01–T06: schema/catalog, Auth/Customer preconditions, invitation/block commands, acceptance/atomicity, independent-session concurrency, and CI/traceability.
- RLS-T01–T04: external-consumer inventory, three-table target-state matrix, current `coach_entities` regression, and CI/rollout evidence.

Each matrix records normative source IDs, setup/actions, expected outcomes and evidence requirements. It also distinguishes designed tests from executed evidence and enumerates unresolved inputs. In particular, Customer archived-state source, external Customer writers/deleters, pinned Auth email semantics, Vault/pgcrypto behavior and external consumers of `audit_events` / `idempotency_records` remain unresolved stop conditions.

**Readiness is unchanged:** CA-02 Foundation PARTIALLY VERIFIED; CA-03/CA-04 execution blocked pending separately authorized implementation and preconditions; Critical RLS blocked pending external-consumer inventory and separate authorization; CA-02 Final closure OPEN. All new scenarios are Designed / Not Run.

Documentation-only change. No application code, SQL, migration, executable test, workflow, hosted resource or database operation was created or run.


## 21. CA-02 Foundation source audit and exit decision — 2026-12-25

A static inspection of the current `main` RTI-02 workflow and scripts is documented in `docs/ca02-ca34-critical-rls-verification-matrices.md` §10.

The inspection confirms that the existing harness has meaningful bounded controls: pinned/checksummed Supabase CLI, PostgreSQL major 17, local-target guard, exact migration replay, Storage assertions, deterministic two-replay fingerprint, independent-session advisory-lock plumbing, redaction and teardown. It also confirms that these do not complete the broader Foundation gate:

- **FND-01 — PARTIAL:** Docker server version and PostgreSQL server version are recorded across separate artifacts, but the resolved PostgreSQL image digest and unified runtime manifest are absent.
- **FND-02 — NOT RUN:** catalog snapshots and equal replay fingerprints exist; a reviewed expected catalog baseline and assertion suite do not.
- **FND-03 — NOT RUN:** Storage-specific checks and catalog metadata exist; general grants/RLS/function-security assertions and effective-role probes do not.
- **FND-04 — PARTIAL:** the workflow uploads evidence and tears down the stack, but the suite runner reports mandatory suites as Not Run without making those statuses fail the workflow; missing artifacts are warnings.

**Foundation exit decision:** not satisfied. Completing FND-01–04 requires harness, executable test and workflow changes, followed by a retained passing CI run. The current documentation-only scope does not authorize or perform those changes. CA-02 remains OPEN / PARTIALLY VERIFIED; no acceptance criterion is waived.
