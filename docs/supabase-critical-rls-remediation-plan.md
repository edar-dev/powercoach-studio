# Supabase Critical RLS Remediation — Implementation Contract

**Assessment date:** 2026-12-18  
**Repository:** `edar-dev/powercoach-studio`  
**Branch:** `feature/coach-athlete-schema-draft`  
**Related PR:** #347 (documentation-only, Open / Draft)  
**Supabase project ref:** `owtkzvphhapjdfibmebl`  
**Database:** PostgreSQL 17.6.1.063  
**Document status:** **READY FOR IMPLEMENTATION IN A PINNED DISPOSABLE ENVIRONMENT — PRODUCTION APPLY BLOCKED**  
**Authorization boundary:** Design and implementation preparation only. This document does not authorize remote SQL execution, migration application, data changes or deployment.

## 1. Objective

Remove the three confirmed Critical public-schema exposure conditions by enforcing least-privilege database access, while preserving existing rows, referential integrity and the current application persistence model.

The remediation covers only:
- `public.custom_exercises`
- `public.audit_events`
- `public.idempotency_records`

It does not consolidate or migrate data, delete tables, change the Coach–Athlete model, modify `public.coach_entities`, alter normalized Customer/Workout/Measurement tables, or change Auth/Storage/Edge Function settings.

## 2. Confirmed baseline

### 2.1 Security state

Supabase Security Advisor reports three Critical `rls_disabled_in_public` findings. A read-only catalog inspection independently confirmed:

| Table | Rows | RLS | anon ACL | authenticated ACL | Existing policies |
|---|---:|---|---|---|---|
| `custom_exercises` | 60 | Disabled | Full table privileges | Full table privileges | None |
| `audit_events` | 0 | Disabled | Full table privileges | Full table privileges | None |
| `idempotency_records` | 0 | Disabled | Full table privileges | Full table privileges | None |

The ACL includes more than CRUD: SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER and MAINTAIN are granted to both API roles. No grant was observed for the PostgreSQL `PUBLIC` pseudo-role; the broad grants are explicit to `anon` and `authenticated`.

All three tables are owned by `postgres`. `service_role` currently has full table privileges. The service-role grants must be preserved.

### 2.2 Schema and relationship facts

**`public.custom_exercises`**
- Columns include UUID `id`, UUID `user_id NOT NULL`, name/description, optional UUID `parent_id`, ordering, timestamps, mobility flag and row version.
- Primary key: `id`.
- Self-reference: `parent_id -> custom_exercises.id ON DELETE RESTRICT`.
- Referenced by `customer_exercise_records.custom_exercise_id ON DELETE RESTRICT`.
- All 60 existing rows have a non-null `user_id`; they currently belong to one distinct owner. No owner identifiers or row contents were retrieved.
- No table policy, trigger or user_id FK was observed.

**`public.audit_events`**
- Columns: UUID `id`, nullable UUID `user_id`, entity type, nullable UUID entity ID, action and occurrence timestamp.
- Primary key: `id`.
- No foreign key, trigger or RLS policy was observed.
- Zero rows at inspection time.

**`public.idempotency_records`**
- Columns: UUID `id`, UUID `user_id NOT NULL`, client key, scope, UUID resource ID and creation timestamp.
- Primary key: `id`.
- Unique index on `(user_id, client_key, scope)`; index on `created_at`.
- No foreign key, trigger or RLS policy was observed.
- Zero rows at inspection time.

Do not infer that the tables are safe to drop or that they have no external consumers solely from their current row counts.

### 2.3 Current repository usage

The current Flutter custom-exercise repository does **not** query `public.custom_exercises`. It uses `OfflineRepositorySupport` and `CoachEntitiesRemote`, which read/write `public.coach_entities` through the authenticated user's JWT. The current Coach entity contract is owner-scoped by `user_id = auth.uid()`.

The current repository files and tracked Supabase Edge Functions inspected for this task contain no call sites for `audit_events` or `idempotency_records`. The current repository does not contain migrations that create these three normalized tables. Their provenance and any external/retired backend consumers are therefore **not established**.

This plan deliberately preserves authenticated owner-scoped CRUD on `custom_exercises` as a compatibility measure for any still-supported legacy client. It makes `audit_events` and `idempotency_records` server-only because they are operational records, have no current repository client call sites and must not be directly exposed through the public API roles. Before deployment, the Project Owner must verify that any external backend that writes these two tables uses `service_role` or a trusted database connection. A backend using `anon` or `authenticated` direct table access must be migrated to a trusted server-side access path before this change is applied.

## 3. Target security contract

### SEC-RLS-01 — custom_exercises

- Enable Row Level Security.
- Revoke all table privileges from `PUBLIC` and `anon`.
- Revoke all current table privileges from `authenticated`, then grant only SELECT, INSERT, UPDATE and DELETE.
- Create one permissive policy for role `authenticated`, command `ALL`:
  - `USING ((select auth.uid()) = user_id)`
  - `WITH CHECK ((select auth.uid()) = user_id)`
- No anonymous policy.
- Preserve `service_role` privileges and existing table owner.
- Preserve all rows, columns, constraints, indexes and foreign keys.
- Do not grant TRUNCATE, REFERENCES, TRIGGER or MAINTAIN to API roles.

The policy must authorize a user to read and mutate only rows whose `user_id` equals their authenticated Auth UID. The explicit WITH CHECK prevents inserting or changing a row to another user's owner ID.

### SEC-RLS-02 — audit_events

- Enable Row Level Security.
- Revoke all table privileges from `PUBLIC`, `anon` and `authenticated`.
- Do not create client-facing policies.
- Preserve existing `service_role` privileges and PostgreSQL owner access.
- Keep the table and schema intact; do not delete or rewrite rows.

### SEC-RLS-03 — idempotency_records

- Enable Row Level Security.
- Revoke all table privileges from `PUBLIC`, `anon` and `authenticated`.
- Do not create client-facing policies.
- Preserve existing `service_role` privileges and PostgreSQL owner access.
- Preserve the unique idempotency index and all records.

### SEC-RLS-04 — no unrelated changes

The migration must not:
- disable or force RLS on any other table;
- change policies/grants on `coach_entities`, `customers`, `workout_plans`, `customer_measurements` or `customer_exercise_records`;
- change Storage, Auth, Edge Functions, extensions, schema ownership or project settings;
- delete, update, copy, backfill or truncate application data;
- add a service-role key to Flutter, web, mobile or other client code.

## 4. Proposed migration shape

The implementation should be one transactional migration in `supabase/migrations/`, with a new timestamp chosen after the migration-ledger reconciliation described in §8. The following is the target SQL contract, not an applied migration:

```sql
begin;

alter table public.custom_exercises enable row level security;
alter table public.audit_events enable row level security;
alter table public.idempotency_records enable row level security;

revoke all privileges on table public.custom_exercises
  from public, anon, authenticated;
revoke all privileges on table public.audit_events
  from public, anon, authenticated;
revoke all privileges on table public.idempotency_records
  from public, anon, authenticated;

grant select, insert, update, delete
  on table public.custom_exercises to authenticated;

create policy custom_exercises_owner_access
  on public.custom_exercises
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

commit;
```

Do not add explicit service-role grants unless the preflight catalog check shows they are missing; the observed remote ACL already grants service-role full privileges. The migration must fail if expected schema objects or role assumptions do not match rather than silently creating a different model.

Do not use `FORCE ROW LEVEL SECURITY`: API roles must be protected by RLS, while the existing trusted owner/service-role execution model remains unchanged.

## 5. Functional and security requirements

| ID | Requirement | Verification |
|---|---|---|
| SEC-F-01 | Anonymous API role cannot SELECT/INSERT/UPDATE/DELETE/TRUNCATE any of the three tables. | Privilege assertions and PostgREST anon tests |
| SEC-F-02 | Authenticated user can CRUD only their own `custom_exercises` rows. | Two-user RLS tests |
| SEC-F-03 | Authenticated user cannot insert a row with another user's `user_id`. | Negative INSERT test |
| SEC-F-04 | Authenticated user cannot change an owned row's `user_id` to another UID. | Negative UPDATE test |
| SEC-F-05 | Authenticated user cannot read or mutate `audit_events` or `idempotency_records`. | Privilege and PostgREST denial tests |
| SEC-F-06 | Trusted `service_role` retains required access to all three tables. | Service-role integration tests |
| SEC-F-07 | Existing `custom_exercises` rows and FKs remain intact. | Before/after counts and catalog diff |
| SEC-F-08 | No unrelated table privilege, RLS or policy changes occur. | Full catalog diff |
| SEC-F-09 | Application's current `coach_entities` custom-exercise flow continues unchanged. | Focused Flutter tests and authenticated smoke test |
| SEC-F-10 | No service-role credential is shipped to a client. | Repository secret/code scan |

## 6. Verification plan

All tests must run first on the pinned disposable PostgreSQL/Supabase environment, never on production.

### 6.1 Catalog assertions

- All three tables exist and have `relrowsecurity = true`.
- `custom_exercises` has exactly the intended authenticated owner policy.
- `audit_events` and `idempotency_records` have no client policies.
- `has_table_privilege('anon', table, privilege)` is false for SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES and TRIGGER on all three.
- The same privilege checks are false for `authenticated` on `audit_events` and `idempotency_records`.
- `authenticated` has only SELECT, INSERT, UPDATE and DELETE on `custom_exercises`.
- `service_role` retains the required server-side privileges.
- Existing PKs, FKs, indexes, columns and ownership are unchanged.

### 6.2 RLS isolation matrix

Use two disposable Auth users, A and B, and an anonymous session:

| Actor | Operation | Expected result |
|---|---|---|
| anon | Read any custom exercise | Permission denied |
| anon | Insert/update/delete/truncate custom exercise | Permission denied |
| A | Read A row | Allowed |
| A | Read B row | No row visible |
| A | Insert row with A UID | Allowed |
| A | Insert row with B UID | RLS violation |
| A | Update A row without changing owner | Allowed |
| A | Update A row to B UID | RLS violation |
| A | Update/delete B row | No row affected |
| A | Read/write audit event | Permission denied |
| A | Read/write idempotency record | Permission denied |
| service_role | Required server-side operations | Allowed |

Tests must assert both positive and negative outcomes. A zero-row UPDATE/DELETE must not be misreported as a successful cross-user mutation.

### 6.3 Data preservation and regression

- Record the pre-migration row count for `custom_exercises` in the disposable fixture.
- Apply the migration and assert the row count is identical.
- Verify every existing fixture row remains associated with the same `user_id`.
- Verify self-parent FK and `customer_exercise_records.custom_exercise_id` FK remain valid.
- Verify `customer_exercise_records` owner RLS still behaves as before.
- Verify the existing Flutter custom exercise flow continues to use `coach_entities`; do not redirect it to the legacy normalized table.
- Verify the current Coach entity read/upsert/soft-delete behavior is unchanged.

### 6.4 Test implementation

Add executable database tests under `supabase/tests/` (pgTAP or the repository's selected SQL test harness) covering the catalog assertions and RLS matrix. Replace no existing test semantics; the current commented `coach_entities_rls.sql` remains a separate checklist and must not be treated as automated evidence.

Add a CI job only after CA-02 establishes a pinned local Supabase CLI/PostgreSQL runtime. The job must:
1. start a clean disposable Supabase stack;
2. apply the complete reconciled migration set;
3. run the RLS test suite;
4. fail on any catalog drift or failed negative authorization assertion;
5. tear down the disposable stack.

## 7. Rollout and recovery

### Pre-deployment checklist

- [ ] Verify external consumers of `audit_events` and `idempotency_records`; ensure trusted server-side credentials/connection are used.
- [ ] Confirm the current `custom_exercises` compatibility requirement; the proposed authenticated owner policy preserves CRUD semantics while closing anon access.
- [ ] Reconcile remote migration history with tracked migration files.
- [ ] Pin Supabase CLI and PostgreSQL 17 in the disposable runtime.
- [ ] Replay all migrations from an empty database.
- [ ] Run catalog, two-user RLS, anon, service-role and application regression tests.
- [ ] Capture pre/post catalog snapshots and data counts.
- [ ] Obtain explicit authorization before any production SQL or migration apply.

### Deployment order

1. Merge no code and make no production change as part of this document task.
2. Implement the migration and tests on a dedicated implementation branch after the environment gate is closed.
3. Validate against a clean disposable database.
4. Verify the target remote catalog and migration ledger again immediately before deployment.
5. Apply only the reviewed security migration using the approved deployment path.
6. Verify anon denial, authenticated owner isolation, service-role access and row preservation.
7. Re-run Supabase Security Advisor and record the disappearance of the three Critical findings.

### Recovery strategy

- The migration is transactional; a failed migration must roll back completely.
- Do **not** define rollback as disabling RLS or restoring broad anon/authenticated grants. That would deliberately reintroduce the confirmed Critical exposure.
- If a supported legacy client fails after deployment, keep RLS enabled and add the narrowest owner-scoped policy/grant required after review. Do not restore anonymous access.
- If a trusted backend fails, repair its server-side credential/connection path; do not grant operational tables to client roles.
- No table drop, data restore or destructive rollback is part of this remediation.

## 8. Blocking dependencies and explicit non-goals

### CA-01 — migration ledger and schema provenance

Remote migration history contains six records versus seven tracked files:
- `access_waitlist` exists remotely but has no corresponding remote migration-history record;
- `coach_entities_customer_maximal` is recorded remotely under a timestamp different from the tracked filename.

The remote database also contains both JSONB `coach_entities` and normalized Coach persistence tables. This remediation does not resolve that broader source-of-truth issue.

**Stop condition:** do not run a broad `supabase db push` or replay pending repository migrations against production until migration-ledger drift is reconciled. The Critical security migration must be tested independently in the disposable environment first.

### CA-02 — disposable runtime

No pinned local Supabase CLI/PostgreSQL runtime, clean reset/replay, executable RLS test suite or concurrency harness is currently evidenced.

**Stop condition:** no migration can be considered production-ready until a clean replay and all RLS tests pass on the pinned disposable runtime.

### External consumer confirmation

The current repository has no call sites for the three normalized tables. Their external provenance remains unknown. Before restricting `audit_events` and `idempotency_records` to service-role access, confirm that no deployed external backend relies on anon/authenticated direct access. If one does, move it to a trusted server-side path first.

### Out of scope

- Review/remediation of `public.handle_new_user()` SECURITY DEFINER execute exposure.
- Auth MFA and leaked-password settings.
- RLS performance policy rewrites and unused-index cleanup.
- Migration-ledger repair and dual persistence source-of-truth resolution.
- Any change to billing, waitlist, Storage, Edge Functions, Coach–Athlete schema or app features.

These remain separate findings and must not be bundled into this migration.

## 9. Definition of Done

The remediation implementation is complete only when all criteria below are evidenced:

1. All three tables have RLS enabled.
2. `anon` has no table privileges on any of the three tables.
3. `authenticated` has no table privileges on `audit_events` or `idempotency_records`.
4. `custom_exercises` allows only authenticated owner-scoped CRUD; cross-user and forged-owner tests fail as expected.
5. `service_role` retains required server access.
6. Existing rows, constraints, indexes and foreign keys are preserved.
7. Current application `coach_entities` flows pass regression tests.
8. No unrelated schema, grants, RLS policies or settings changed.
9. Supabase Security Advisor no longer reports the three Critical findings.
10. Migration replay and all database tests pass in the pinned disposable environment.
11. Production deployment, if separately authorized, is verified and documented.

**Readiness decision:** The security contract and migration shape are sufficiently specified for implementation planning. Production application remains blocked by CA-02 runtime evidence, external consumer confirmation and explicit production authorization. The `access_waitlist` ledger gap is now a Project Owner-accepted historical exception, not an outstanding repair prerequisite.

## 10. Change boundary

This document is design/handover only. No migration file, SQL test, application code or CI workflow was created. No production table, row, grant, policy, Auth setting, Storage object, Edge Function or Supabase project setting was modified.


## 11. Cursor implementation handover

This handover is the execution contract for the bounded remediation. Cursor may inspect and implement only after the preconditions below are satisfied and the Project Owner explicitly starts implementation.

### 11.1 Preconditions — mandatory stop gates

1. Confirm the external backend consumer check for `audit_events` and `idempotency_records`. If a deployed consumer uses anon/authenticated direct access, migrate it to a trusted server-side access path before applying SEC-RLS-02/03.
2. Verify that the accepted `access_waitlist` historical exception is recorded in the current CA-01 runbook and that the implementation branch's migration set contains no unreviewed historical migrations. Do not run `supabase db push` if it would apply unreviewed migrations; do not run `migration repair` or replay the waitlist SQL.
3. Establish and pin the disposable Supabase CLI + PostgreSQL 17 runtime under CA-02.
4. Prove a clean `supabase db reset` / full migration replay before adding the security migration.
5. Run the existing test baseline and capture catalog/data-count snapshots in the disposable environment.

If any precondition fails, stop and report the exact blocker. Do not bypass it by applying SQL manually to production.

### 11.2 Implementation tasks

| Task | Scope | Deliverable | Acceptance |
|---|---|---|---|
| SEC-IMP-01 | Runtime and migration preflight | Pinned local runtime and reconciled migration baseline | Clean reset/replay succeeds |
| SEC-IMP-02 | Database migration | One transactional migration implementing §3/§4 | Only three target tables change; no DML/data loss |
| SEC-IMP-03 | Database tests | Executable catalog and RLS tests under `supabase/tests/` | Full anon/A/B/service-role matrix passes |
| SEC-IMP-04 | Regression | Current `coach_entities` custom-exercise flow and dependent FK checks | Existing Flutter and DB behavior remains intact |
| SEC-IMP-05 | CI | Supabase local stack + migration replay + DB tests | CI fails on migration, policy or privilege regression |
| SEC-IMP-06 | Release evidence | Before/after catalog, counts and Security Advisor result | Three Critical findings absent; no unrelated drift |

No application code change is expected for the current Flutter custom-exercise path because it persists through `coach_entities`. Any external backend change discovered in SEC-IMP-01 is a separate prerequisite and must be included in the implementation scope before database privileges are revoked.

### 11.3 Suggested implementation sequence

1. Create a dedicated implementation branch from `main` in accordance with `AGENTS.md`; do not implement on this documentation PR branch.
2. Run the repository's existing Flutter baseline (`flutter analyze`, `flutter test test/`) and the clean database replay.
3. Add the transactional migration only after the migration history has been reconciled.
4. Add executable tests for privilege catalog assertions, anon denial, authenticated owner isolation, forged-owner rejection, operational-table denial and service-role access.
5. Add data-preservation and FK regression assertions.
6. Run `supabase test db`, full migration reset/replay, `flutter analyze` and `flutter test test/`.
7. Inspect the complete schema/grant/policy diff; confirm only the three named tables changed.
8. Open a focused implementation PR with test logs and before/after evidence.
9. Deploy only after separate production authorization; verify the three Security Advisor findings are cleared.

### 11.4 Cursor guardrails

- Treat §§1–10 as normative; do not invent product behavior or broaden the table scope.
- Do not drop or rename tables, migrate rows, change table ownership, or rewrite normalized/JSONB persistence.
- Do not add a direct `custom_exercises` client path; the current app uses `coach_entities`.
- Do not expose `audit_events` or `idempotency_records` to anon/authenticated for convenience.
- Do not put service-role credentials in client code, test fixtures committed to Git, logs or PR output.
- Do not restore insecure grants or disable RLS as rollback.
- Do not apply any migration or SQL to the connected production project.
- Report all assumptions, exact commands, test outcomes and catalog deltas. A test not run must remain Not run.

**Handover status:** Ready for bounded implementation after the mandatory preconditions. Production execution remains separately gated.

## 12. Updated readiness after CA-01 historical-exception decision — 2026-12-18

The Project Owner accepted the missing `20261012120000_access_waitlist` ledger row as a documented historical exception. This resolves that specific migration-ledger discrepancy; it does not establish exact remote ledger parity and does not authorize `migration repair`, SQL replay or any production mutation.

The repository-side consumer review confirms that the current inspected Flutter custom-exercise path uses `coach_entities`, not `custom_exercises`. It found no current tracked repository call sites for `audit_events` or `idempotency_records`. This does not rule out deployed Edge Functions, SQL/jobs, BI, legacy clients or third-party consumers. The external-consumer confirmation in §8/§11.1 remains mandatory.

**Current disposition:**
- Security contract: complete for implementation planning.
- External consumer inventory: open; must be confirmed before restricting operational tables to service-role access.
- CA-02 runtime/replay/RLS tests: Not run; the GitHub Actions local-runtime route is documented, but its dedicated workflow and test harness have not yet been implemented or executed.
- Production apply: blocked. No SQL or migration may be applied to production under this preparation work.
- Release: blocked until the three Critical findings are remediated and verified, with Security Advisor and regression evidence retained.

The waitlist historical exception is not a reason to block the RLS remediation plan. The GitHub Actions route removes the need for a local Docker host or hosted Supabase project, but the dedicated workflow/runtime evidence and external-consumer confirmation remain hard stop gates. No remote query or mutation was performed by this documentation update.
