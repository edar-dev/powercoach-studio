# RTI-02C — Storage Migration Compatibility Resolution

**Status:** COMPLETE — repository correction merged to `main`; clean exact local replay and CI verification passed. Hosted reconciliation and CA-02 remain outside this completion boundary.  
**Project Owner decision:** D-RTI02C-01 approved 2026-12-19.  
**Related work:** RTI-02 harness PR #351; harness exact-replay and catalog-verification enhancements merged via PR #353 (`24f29abf48802d81d7fe784da25b308be37433a0`). The migration correction was merged through PR #352.

## 1. Decision record

The Project Owner approved correction of the historical migration while the product is still in active development and is not yet production.

The authorization is narrowly limited to removing this statement from `supabase/migrations/20260808220000_user_backups_storage.sql`:

```sql
alter table storage.objects enable row level security;
```

The bucket insertion and all four existing `user_backups_*` policy definitions must remain unchanged in semantics. This decision supersedes D-RTI02B-3's historical-migration immutability rule only for this exact statement in this exact migration. D-RTI02B-6 remains applicable: compatibility replay is not equivalent to exact tracked replay.

No hosted/remote database operation, migration-ledger update, repair, deployment, or production mutation is authorized.

## 2. Objective

Remove the platform-ownership-incompatible RLS enablement statement from the tracked Storage migration so that the exact tracked migration set can be replayed on a clean local Supabase runtime, while preserving the user-backup bucket and all four ownership-scoped policies.

The local runtime evidence showed that the local role cannot alter platform-owned `storage.objects` (SQLSTATE 42501), while Storage RLS is already enabled by the platform. The approved compatibility replay succeeded with the statement omitted and all four policies verified. The correction moves that already-validated omission into the tracked migration; it does not itself constitute replay evidence.

## 3. Approved change and scope

Target file: `supabase/migrations/20260808220000_user_backups_storage.sql`.

Remove only the approved `ALTER TABLE` statement. Preserve without semantic changes:
- idempotent insertion of the private `user-backups` bucket;
- `user_backups_select_own`;
- `user_backups_insert_own`;
- `user_backups_update_own`;
- `user_backups_delete_own`;
- the authenticated role and the existing bucket-id / first-folder-segment UID predicates.

No other SQL, bucket configuration, policy role, command, or predicate change is in scope. Comments may explain that RLS is platform-managed, but must not change behavior.

## 4. Existing database treatment

The original migration has already been applied/recorded in the hosted migration history according to the existing CA-01/CA-02 inventory. Therefore:
- do not rerun the corrected historical migration against the hosted database;
- do not run `supabase db push`, `migration repair`, remote SQL, or any linked/hosted command;
- do not change the hosted migration ledger;
- treat the corrected migration as the canonical source for future clean disposable installs;
- existing environments that already applied the original migration retain their existing bucket/policies; do not infer exact SQL provenance from catalog parity.

Any future hosted reconciliation, remote migration execution, or environment-specific repair requires a separate explicit decision.

## 5. Functional requirements

- **FR-01:** The migration creates the private `user-backups` bucket idempotently using the existing insert semantics.
- **FR-02:** The migration defines the four existing policies for authenticated users only.
- **FR-03:** Each policy limits access to the `user-backups` bucket and objects whose first path segment equals the authenticated user's UID.
- **FR-04:** The migration does not attempt to alter platform-owned Storage table RLS configuration.
- **FR-05:** The migration does not grant anonymous access or widen existing access.

## 6. Non-functional requirements

- **NFR-01 Reproducibility:** A clean local replay of all tracked migrations completes without a temporary SQL transformation.
- **NFR-02 Platform compatibility:** The migration relies on the Supabase Storage platform's RLS baseline for `storage.objects`.
- **NFR-03 Safety:** All destructive replay/reset operations are guarded and restricted to a disposable local runtime.
- **NFR-04 Traceability:** The exact diff, file hash, runtime versions, command output and replay result are retained.
- **NFR-05 Non-interference:** No hosted database, remote ledger, production data, application behavior, or unrelated migration is changed.

## 7. Acceptance criteria

- **AC-01 Exact diff:** The only SQL statement removed from the target migration is the approved `ALTER TABLE` statement. All remaining SQL statements and policy predicates are unchanged.
- **AC-02 Static policy preservation:** Static inspection confirms the bucket insertion and exactly four expected policy definitions remain.
- **AC-03 Clean exact replay:** On a clean disposable local Supabase runtime, the complete tracked migration set executes in order without transformation or skipped migration.
- **AC-04 Storage RLS baseline:** After replay, `storage.objects.relrowsecurity = true`.
- **AC-05 Policy catalog:** All four expected policies exist with the expected command, role, USING and WITH CHECK expressions.
- **AC-06 Bucket catalog:** `user-backups` exists and is private.
- **AC-07 Determinism:** Two clean exact replays produce comparable migration ledger and catalog fingerprints; differences are reported and explained.
- **AC-08 Existing database non-interference:** No hosted migration execution, repair, DDL, DML, ledger update, or deployment is performed. Existing-database behavior is documented separately from fresh-install replay.
- **AC-09 Harness classification:** Exact tracked replay is reported independently from any compatibility replay. A passing exact replay must not be attributed to the old compatibility transformation.
- **AC-10 Scope:** No other migration, schema, RPC, RLS policy, application source, workflow, secret, or hosted resource is modified.
- **AC-11 Evidence:** Retain redacted logs, exact commit SHA, migration hash, runtime versions, ledger/catalog fingerprints, and test summary.

## 8. Verification plan

1. Inspect the complete diff against the pre-change migration and prove the one-statement removal.
2. Run static SQL checks and verify the four policy definitions and bucket insert remain unchanged.
3. Run the existing RTI-02 local-only guard before any destructive command.
4. Start the pinned local Supabase/PostgreSQL 17 runtime on an ephemeral GitHub-hosted runner.
5. Execute the complete tracked migration set from a clean database without temporary-copy transformation.
6. Verify bucket privacy, RLS state, policy catalog expressions, migration ledger and catalog fingerprint.
7. Tear down the local stack and retain redacted evidence.
8. Repeat from a second clean local database and compare results.
9. Keep the existing hosted database untouched. No remote read/write is part of this task unless separately authorized.

## 9. Explicitly prohibited

- Any hosted/production Supabase command, SQL or mutation.
- `supabase link`, `db push`, `migration repair`, remote migration replay or deployment.
- Rewriting any migration other than the exact one-statement correction above.
- Changes to bucket identity/privacy, policy semantics, role scope or UID path predicate.
- Changes to Coach–Athlete schema/RPC/RLS, application persistence or product behavior.
- Treating the prior compatibility replay as evidence that the corrected exact replay passed.
- Marking CA-02 or release readiness complete without the required retained evidence.

## 10. Verification status and merge record (2026-12-25)

The corrected migration was verified by the RTI-02 local-only harness and merged to `main`.

### Migration verification evidence

- **RTI-02 run #27:** [51674358338](https://github.com/edar-dev/powercoach-studio/actions/runs/51674358338) passed on the corrected migration change. The harness classified the execution as `replay_mode=exact_tracked`; exact tracked replay passed and compatibility replay was not required.
- All seven tracked migrations were applied in order on a clean disposable local runtime.
- Storage RLS was enabled; exactly one private `user-backups` bucket and the four expected policies were verified, including commands, `authenticated` role, bucket predicate and UID-folder predicates.
- Two clean exact replays produced the same catalog fingerprint (`0f031c4e…`) with no catalog differences.
- **Evidence artifact:** [RTI-02 redacted evidence](https://github.com/edar-dev/powercoach-studio/actions/runs/51674358338/artifacts/17804551027).

### Final-head workflow verification

After the documentation update commit on the PR branch, GitHub reran the workflows against head commit `76268041e903b509c3984f38ccfce65c6ceabbf5`:

- **RTI-02 database harness #28:** [51675500494](https://github.com/edar-dev/powercoach-studio/actions/runs/51675500494) — completed successfully, including local-only harness, evidence upload and disposable runtime teardown.
- **Flutter CI #959:** [51675500541](https://github.com/edar-dev/powercoach-studio/actions/runs/51675500541) — completed successfully; static analysis, both unit/widget test shards, SonarQube Cloud and aggregate test job passed.

### Merge record

- **PR:** [#352](https://github.com/edar-dev/powercoach-studio/pull/352)
- **Merged:** 2026-12-25, using squash.
- **Merge commit on `main`:** `bdabff21255d00ba36fe6e22dcfee8fff2fbdf5`.
- **Harness PR #353 merge commit:** `24f29abf48802d81d7fe784da25b308be37433a0`.

### Acceptance-criteria evidence status

- **AC-01–AC-02:** covered by the reviewed migration diff and static policy-preservation checks.
- **AC-03–AC-07:** passed by the exact tracked replay and retained local evidence.
- **AC-08:** no hosted database, remote migration ledger, production data or deployment was accessed or changed during this work. This is a non-interference statement about this activity, not proof of hosted-state reconciliation.
- **AC-09:** exact tracked replay and compatibility replay were classified separately; the successful corrected-migration run was exact tracked replay.
- **AC-10:** change remained within the approved migration correction and associated documentation/harness verification scope.
- **AC-11:** redacted run evidence and workflow results are retained at the links above.

## 11. Remaining boundaries

No RTI-02C repository-correction, clean local replay or CI verification work remains open.

The following are explicitly **not** completed by RTI-02C:

- Historical execution provenance and migration-ledger reconciliation for an already-existing hosted database.
- Hosted database state reconciliation or environment-specific repair.
- Any hosted migration execution, deployment or release operation.
- CA-02 and overall release readiness.

Existing databases that already applied the original migration must not rerun the corrected historical migration. Any hosted reconciliation, remote migration execution, repair or deployment requires a separate explicit decision.

## 12. Completion boundary

For the bounded RTI-02C scope in this PR, AC-01–AC-11 have been verified as recorded above. The repository correction and clean exact local replay are complete. This does not imply hosted deployment, remote ledger reconciliation, completion of CA-02, or release readiness.
