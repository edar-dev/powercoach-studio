# Critical RLS hosted rollout runbook

**Status:** Read-only procedure. **Not executed.**  
**Authorization:** This document does not authorize hosted query, hosted mutation, production apply, deployment, or merge.  
**Date of hosted facts used:** 2026-12-28 read-only inspection already supplied to this workstream. This runbook does **not** re-query hosted.

Disposable target-state verification may be Pass. Hosted production remediation remains **Blocked**. External consumer inventory is **incomplete**. DDL provenance is **incomplete**. CA-02 Final Closure remains **Open**.

## 1. Purpose and non-goals

This runbook is the hosted apply procedure that would be used only after separate Project Owner approval. It records the approved target state, the already supplied hosted baseline, unresolved consumers, preflight, backup/rollback, deployment sequence, post-deployment verification, and approval gates.

It does not:
- query or change project `owtkzvphhapjdfibmebl`
- add a production migration
- invent a migration ledger
- invent owners for unresolved consumers
- treat consumer discovery as proof that no external consumers exist

## 2. Current hosted state

Source: already supplied 2026-12-28 read-only findings. No row contents were read.

| Item | Supplied value |
|---|---|
| Project ref | `owtkzvphhapjdfibmebl` |
| Database version | PostgreSQL 17.6.1.063 |
| `public.custom_exercises` | owner `postgres`; RLS disabled; no policies; `anon` and `authenticated` broad table privileges; `service_role` full table privileges; 60 rows |
| `public.audit_events` | same owner, RLS, policy and grant state; 0 rows |
| `public.idempotency_records` | same owner, RLS, policy and grant state; 0 rows |
| `public.customer_exercise_records` | 2 rows; dependent FK to `custom_exercises`; existing owner RLS policy |
| Migration ledger | **Not supplied** in the 2026-12-28 facts. Do not invent a ledger. Historical CA-01 notes from 2026-12-18 are a separate historical record, not a 2026-12-28 re-observation. |
| DDL provenance | **Incomplete.** The three Critical tables are absent from the tracked clean migration replay. |

## 3. Exact approved target state

Apply only after approval, and only to the three Critical tables:

**`public.custom_exercises`**
- Enable RLS.
- Revoke all from `PUBLIC` and `anon`.
- `authenticated` gets SELECT, INSERT, UPDATE, DELETE only.
- Exactly one owner policy: `USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id)`.
- Preserve `service_role`.
- Do not enable FORCE RLS.

**`public.audit_events` and `public.idempotency_records`**
- Enable RLS.
- Revoke all from `PUBLIC`, `anon` and `authenticated`.
- No client policies.
- Preserve `service_role` and `postgres` owner access.
- Preserve indexes, constraints and rows.

Do not change `customer_exercise_records`, `customers`, `coach_entities`, Storage, Auth, Edge Functions, or unrelated grants.

Approved disposable SQL shape, not a production migration:

```sql
alter table public.custom_exercises enable row level security;
alter table public.audit_events enable row level security;
alter table public.idempotency_records enable row level security;

revoke all privileges on table public.custom_exercises from public, anon, authenticated;
revoke all privileges on table public.audit_events from public, anon, authenticated;
revoke all privileges on table public.idempotency_records from public, anon, authenticated;

grant select, insert, update, delete on table public.custom_exercises to authenticated;

create policy custom_exercises_owner_access
  on public.custom_exercises
  for all
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
```

## 4. External consumers requiring confirmation

Already found, and **not** proof that no external consumers exist:
- no references in the seven deployed Edge Functions
- no matching PostgreSQL function references
- no `pg_cron`
- no tracked Flutter direct references

Each consumer below requires confirmation before rollout. The owner field is unresolved where no owner is known.

| Consumer class | Owner | Confirmation required |
|---|---|---|
| Deployed backends | unresolved | Whether any backend reads or writes the three tables, and with which role |
| Legacy clients | unresolved | Whether any supported client uses `anon` or `authenticated` table access |
| External services | unresolved | Third-party or retired integrations |
| BI / reporting | unresolved | Read paths and credentials |
| Scheduled jobs | unresolved | Job identity and write path |
| Roles and access paths | unresolved | Exact role used by every remaining consumer |

If any confirmed consumer uses `anon` or `authenticated` direct access to `audit_events` or `idempotency_records`, migrate it to a trusted server-side path before restricting those tables.

## 5. Preflight checks

Do not start these checks until a later authorized hosted inspection exists. This runbook itself does not perform them.

1. Confirm the target project ref is `owtkzvphhapjdfibmebl` and the operator is explicitly authorized.
2. Re-read catalog only: owner, RLS, FORCE RLS, policies, grants, indexes, constraints, triggers for the three Critical tables and `customer_exercise_records`.
3. Re-read aggregate row counts only. Do not select row contents unless a separate data-access approval exists.
4. Confirm the live catalog still matches the supplied 2026-12-28 baseline, or stop and re-approve if it changed.
5. Confirm no unexpected policy already exists on the three tables.
6. Confirm `service_role` still has the required privileges.
7. Confirm the consumer matrix in §4 is complete, with every owner resolved or explicitly accepted as unresolved by the Project Owner.
8. Confirm DDL provenance and ledger treatment are decided by the Project Owner. Do not invent a ledger entry.
9. Confirm disposable verification evidence for the exact approved SQL is retained.
10. Confirm a rollback owner and backup method are approved.

## 6. Backup and rollback

Backup, before any approved apply:
- Catalog snapshot of the three tables: owner, RLS flags, policies, grants, indexes, constraints.
- Aggregate row counts only, unless a separate data backup approval exists.
- Retain the snapshot with the approval record.

Rollback rule:
- Do **not** disable RLS or restore broad `anon`/`authenticated` grants. That would reintroduce the Critical exposure.
- If a supported legacy client fails, keep RLS enabled and add only a reviewed, narrower owner-scoped policy if separately approved.
- If a trusted backend fails, repair its server-side credential or connection path.
- No table drop, truncate, or data rewrite is part of this remediation.

## 7. Deployment sequence

Execute only after every gate in §9 is approved.

1. Record the authorized operator, time, and target project.
2. Capture the preflight catalog and counts.
3. Apply the approved target-state SQL as one reviewed change.
4. Stop immediately if the statement set differs from §3.
5. Do not combine this change with CA-03/CA-04, CA-09, ledger repair, or unrelated grants.

## 8. Post-deployment verification

After an authorized apply, verify without reading row contents unless separately approved:
- RLS enabled on all three tables; FORCE RLS still off.
- `anon` cannot SELECT, INSERT, UPDATE, DELETE or TRUNCATE.
- `authenticated` can CRUD only its own `custom_exercises` rows and cannot forge `user_id`.
- `authenticated` cannot read or mutate `audit_events` or `idempotency_records`.
- `service_role` retains required access.
- `postgres` owner access preserved.
- `custom_exercises` self-FK unchanged.
- `customer_exercise_records` FK, policy and trigger unchanged.
- Row counts unchanged.
- No unrelated table, schema, policy, function or grant changes.
- Security Advisor no longer reports the three Critical findings.

## 9. Explicit approval gates

All of the following remain required. None is granted by this runbook.

| Gate | Status |
|---|---|
| External consumer confirmation | Incomplete; owners unresolved |
| DDL provenance | Incomplete; owned by a separate workstream |
| Migration ledger decision | Not supplied; do not invent |
| Hosted preflight re-read | Not authorized here |
| Backup/rollback owner | unresolved |
| Production apply | Not authorized |
| Deployment | Not authorized |
| CA-02 Final Closure | Open |

## 10. Safety

This runbook was written and not executed. No hosted query or mutation, production operation, deployment, production migration, or CA-09 consumer work was performed.
