# Critical RLS — disposable verification matrix and readiness

**Date:** 2026-12-28  
**Scope:** Local disposable reproduction and target-state verification only.  
**Not authorized:** hosted mutation, production apply, deployment, merge, Flutter/UI changes, or production migrations that assume these tables exist in the tracked clean migration history.

This document records the Critical RLS matrix for the disposable harness. It does **not** declare Critical RLS production remediation complete and does **not** declare CA-02 Final Closure.

## 1. Hosted observation used as the reconstruction source

Read-only hosted inspection of project `owtkzvphhapjdfibmebl` on 2026-12-28 established the facts below. This workstream did **not** query hosted again and did **not** use hosted credentials. No row contents were read.

| Item | Observed value |
|---|---|
| Project ref | `owtkzvphhapjdfibmebl` |
| Database version | PostgreSQL 17.6.1.063 |
| `public.custom_exercises` rows | 60 |
| `public.audit_events` rows | 0 |
| `public.idempotency_records` rows | 0 |
| `public.customer_exercise_records` rows | 2 |
| Table owner | `postgres` for all three Critical tables |
| RLS | Disabled; no policies |
| `anon` / `authenticated` | Broad table privileges |
| `service_role` | Full table privileges retained |
| Migration ledger | **Not supplied** in the 2026-12-28 inspection facts. Historical CA-01 docs (2026-12-18) record six remote ledger rows versus seven tracked files, including the accepted `access_waitlist` historical exception. That historical ledger is not treated as a 2026-12-28 re-observation. |
| Edge Function inventory | Historical CA-01 docs list seven deployed functions. The 2026-12-28 facts supplied for this workstream state that consumer inventory already found no references in those seven deployed Edge Functions. Function source/config parity and runtime behaviour were not re-certified here. |
| DDL provenance | **Gap.** The three Critical tables and the dependent normalized Customer tables are absent from the tracked clean migration replay. No tracked `CREATE TABLE` provenance is established. |

### Table definitions reproduced locally

`public.custom_exercises`: `id uuid NOT NULL` PK; `user_id uuid NOT NULL`; `name text NOT NULL`; `description text NULL`; `parent_id uuid NULL`; `sort_order integer NULL`; `created_at timestamptz NOT NULL`; `updated_at timestamptz NOT NULL`; `is_mobility boolean NOT NULL DEFAULT false`; `row_version integer NOT NULL DEFAULT 0`; FK `parent_id` REFERENCES `custom_exercises(id)` ON DELETE RESTRICT; indexes PK `id`, `parent_id`, `user_id`.

`public.audit_events`: `id uuid NOT NULL` PK; `user_id uuid NULL`; `entity_type varchar(64) NOT NULL`; `entity_id uuid NULL`; `action varchar(32) NOT NULL`; `occurred_at_utc timestamptz NOT NULL`; indexes PK `id`, `occurred_at_utc`, `(user_id, occurred_at_utc)`; no triggers or other constraints observed.

`public.idempotency_records`: `id uuid NOT NULL` PK; `user_id uuid NOT NULL`; `client_key varchar(128) NOT NULL`; `scope varchar(64) NOT NULL`; `resource_id uuid NOT NULL`; `created_at timestamptz NOT NULL`; indexes PK `id`, `created_at`, unique `(user_id, client_key, scope)`; no triggers or other constraints observed.

Dependent `public.customer_exercise_records`: `id uuid NOT NULL DEFAULT gen_random_uuid()`; `customer_id uuid NOT NULL`; `user_id uuid NOT NULL`; `custom_exercise_id uuid NOT NULL`; `value numeric(12,4) NOT NULL`; `unit text NOT NULL DEFAULT ''`; `recorded_at date NOT NULL`; `note text NULL`; `created_at timestamptz NULL DEFAULT now()`; `updated_at timestamptz NULL DEFAULT now()`; `row_version integer NOT NULL`; FK to `customers(id)` ON DELETE CASCADE; FK to `auth.users(id)` ON DELETE CASCADE; FK to `custom_exercises(id)` ON DELETE RESTRICT; indexes on `custom_exercise_id`, `customer_id`, `recorded_at`, `user_id` and PK; trigger `set_customer_exercise_records_updated_at` invoking `public.handle_updated_at()`; existing RLS policy restricts rows by `auth.uid() = user_id`.

`public.handle_updated_at()` sets `NEW.updated_at = pg_catalog.now()` and returns `NEW`.

`public.customers` has `id uuid` PK and `user_id uuid NOT NULL` referencing `auth.users(id)` ON DELETE CASCADE. Remaining `customers` columns are **not documented** in the captured hosted catalog in this repository. The disposable fixture therefore creates only those two identity columns and records the gap rather than guessing.

Hosted index names, constraint names, `customer_exercise_records` policy name/commands, and the full `handle_updated_at()` catalog attributes beyond the observed assignment were **not supplied**. Local names are disposable reconstruction labels.

## 2. Approved target state applied only in the disposable runtime

- `custom_exercises`: enable RLS; revoke all from `PUBLIC` and `anon`; `authenticated` gets SELECT, INSERT, UPDATE, DELETE only; exactly one owner policy `USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id)`; preserve `service_role`; do not enable FORCE RLS.
- `audit_events` and `idempotency_records`: enable RLS; revoke all from `PUBLIC`, `anon` and `authenticated`; no client policies; preserve `service_role` and `postgres` owner access; preserve indexes, constraints and rows.

Harness files:

- `supabase/harness/critical-rls-baseline-fixture.sql`
- `supabase/harness/critical-rls-target-state.sql`

These files are **not** added to `supabase/migrations/`.

## 3. Executable suites and PR #361 gate

The suite runs only after FND-03 baseline assertions complete. FND-03 literals stay intact. The PR #361 registry gate is `pr-361-critical-rls-disposable`. It fails only for this PR's mandatory set. Missing, skipped, required-but-not-run, or failed is not Pass.

| Classification | Meaning on this branch |
|---|---|
| Mandatory | FND-01..04, CRLS-BASELINE, CRLS-01..12. Must Pass with retained evidence. |
| Not applicable | CA34, GoTrue, OUTBOX-01 and OUTBOX-08 are owned by PR #360. Visible, never Pass here. |
| Deferred | OUTBOX-02..07 belong to CA-09. Visible, never Pass here, and not added as executable suites. |
| Required but not run | A mandatory suite that did not execute. Blocks the gate. |
| Failed | A mandatory suite executed and did not hold. Blocks the gate. |

| Suite | Assertion |
|---|---|
| CRLS-BASELINE | Disposable fixture matches the observed insecure baseline |
| CRLS-01 | RLS enabled on all three Critical tables |
| CRLS-02 | No unintended FORCE RLS |
| CRLS-03 | `anon` cannot SELECT, INSERT, UPDATE, DELETE or TRUNCATE |
| CRLS-04 | `authenticated` CRUD only its own `custom_exercises` rows |
| CRLS-05 | `authenticated` cannot insert or update a forged owner UID |
| CRLS-06 | `authenticated` cannot read or mutate `audit_events` or `idempotency_records` |
| CRLS-07 | `service_role` retains required access |
| CRLS-08 | `postgres` owner access preserved |
| CRLS-09 | `custom_exercises` self-FK unchanged |
| CRLS-10 | `customer_exercise_records` FK to `custom_exercises` unchanged |
| CRLS-11 | `customer_exercise_records` policy and trigger unchanged |
| CRLS-12 | No unrelated table, schema, policy, function or grant changes |

PostgREST checks use real local GoTrue JWTs and synthetic users.

## 4. Consumer inventory and production gate

Already found, and **not** treated as proof that no external consumers exist:

- no references in the seven deployed Edge Functions
- no matching PostgreSQL function references
- no `pg_cron`
- no tracked Flutter direct references

Production rollout stays **Blocked** until the Project Owner confirms deployed backends, legacy clients, external services, BI/reporting, scheduled jobs, and roles and access paths.

| Gate | Status |
|---|---|
| Disposable target-state verification | Eligible for Pass only with retained executable evidence |
| Critical RLS production remediation | **Blocked / not complete** |
| Hosted compatibility | **Not proven** |
| CA-02 Final Closure | **Open** |

## 5. Runtime pins

PostgreSQL 17.12, Supabase image 17.12.0.009, CLI 3.7.0. This workstream does not change the runtime.
