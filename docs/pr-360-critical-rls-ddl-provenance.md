# Critical RLS DDL provenance search

**Date:** 2026-12-28
**Scope:** repository history, fetched branches, tracked SQL, EF migration traces, and docs. No hosted database was queried.
**Result:** original DDL was **not found**. Missing columns and constraints were not guessed.

## Search

Searched every fetched ref for `CREATE TABLE` of:

- `public.custom_exercises`
- `public.audit_events`
- `public.idempotency_records`
- `public.customer_exercise_records`
- `public.customers`

Also searched tracked migrations, `docs/sql/`, Dart models, and `docs/coach-athlete-ca01-ca02-environment-readiness.md`.

## Findings

| Object | Original DDL in this repository | What was found | Required owner |
|---|---|---|---|
| `public.custom_exercises` | Not found | Named in the 2026-12-18 hosted inventory. The remediation plan lists some columns, the primary key, the self-FK and the FK from `customer_exercise_records`. That list is not a complete `CREATE TABLE`. | Project Owner |
| `public.audit_events` | Not found | Remediation plan lists columns and the primary key. No indexes or constraints beyond that description. | Project Owner |
| `public.idempotency_records` | Not found | Remediation plan lists columns, the primary key, and two indexes. | Project Owner |
| `public.customer_exercise_records` | Not found | Hosted inventory records 2 rows and an `updated_at` trigger. Column list is not in the repository. | Project Owner |
| `public.customers` | Not found | Hosted inventory records 2 rows and an `updated_at` trigger. Column list is not in the repository. | Project Owner |

`public.coach_athlete_audit_events` is a different table created by a tracked Coach–Athlete migration. It is not the Critical RLS table `public.audit_events`.

No Entity Framework migration file that creates these tables is tracked. The hosted database historically contained `__EFMigrationsHistory` with zero rows. That history table is not a DDL source.

PR #361 contains `supabase/harness/critical-rls-baseline-fixture.sql`. That file is a disposable reconstruction for PR #361. It was not copied onto this branch. Its own header states that remaining `customers` columns are not documented and that the `handle_updated_at()` body beyond the observed assignment is not documented. A reconstruction is not original DDL provenance.

## Consequence

DDL provenance remains incomplete. The Project Owner must provide the original migration, EF source, or an authorized catalog export before those definitions can be treated as known. This search does not authorize a hosted query.
