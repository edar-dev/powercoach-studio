# RTI-02B — Storage migration compatibility decisions

**Repository:** edar-dev/powercoach-studio  
**PR:** #351  
**Approval date:** 2026-12-19  
**Status:** D-RTI02B-3 and D-RTI02B-6 APPROVED by Project Owner.

## D-RTI02B-3 — Temporary compatibility replay

**Decision:** Approved.

The harness may create an isolated, disposable copy of the tracked Supabase project and omit exactly the statement:

`alter table storage.objects enable row level security;`

from the temporary copy of `20260808220000_user_backups_storage.sql`. The original tracked migration, its contents, ordering, and migration history must remain unchanged.

Rationale: Supabase Storage owns `storage.objects`; the local `postgres` role cannot alter that table. Storage RLS is already enabled by the platform. The approved exception does not change policy definitions or bucket behavior.

Mandatory controls:
- Copy the project into a unique temporary directory; never edit the checkout's tracked migration.
- Verify exactly one matching statement exists before transformation; fail closed otherwise.
- Record SHA-256 for the tracked and transformed copies and retain the exact one-line diff.
- Prove `storage.objects.relrowsecurity = true` in the running local database.
- Verify all four `user_backups_*` policies exist after replay.
- Run only on an ephemeral GitHub-hosted runner and local disposable Supabase stack.
- Remove the temporary project and stop the local stack on every exit path.
- No hosted target, `supabase link`, `db push`, migration repair, production credentials or data.

## D-RTI02B-6 — Acceptance classification

**Decision:** Approved.

A compatibility replay is **not equivalent** to an exact replay of all tracked migration SQL. Report these results separately:

1. **Exact tracked replay:** Passed / Blocked / Not Run.
2. **Approved compatibility replay:** Passed / Failed / Not Run.
3. **Storage RLS preflight and policy verification:** Passed / Failed / Not Run.

A successful compatibility replay may establish that the disposable runtime and subsequent harness checks work under the approved platform compatibility exception. It must not be reported as a clean exact replay, must not silently close AC-06's original-replay blocker, and does not by itself satisfy CA-02 migration readiness.

## Preserved boundaries

- No tracked historical migration or migration ledger is edited.
- No Coach–Athlete schema, RPC, RLS or feature behavior is implemented.
- No hosted migration or production operation is authorized.
- RTI-03 remains unauthorized.
- D-01 and the authoritative persisted Customer `isArchived` source remain OPEN / UNKNOWN.
