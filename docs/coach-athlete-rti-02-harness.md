# RTI-02 — Local migration/runtime harness

**Status:** Implemented harness for local/disposable verification only.  
**Authorization:** D-04 / `docs/coach-athlete-rti-02-migration-runtime-harness-task.md`.  
**Does not authorize:** RTI-03, CA-03/CA-04 schema, hosted operations, migration repair, or release.

This document is the developer/CI invocation guide. Execution evidence belongs in the RTI-02 report for the exact commit.

The harness selects replay mode from the tracked Storage migration. If the approved RLS enablement statement is absent, it runs the tracked migration set unchanged and classifies the result as **exact tracked replay**; it does not apply a compatibility transformation. If the statement is present (legacy baseline), it retains the separately classified historical exact-probe / temporary compatibility-replay path. A failure in exact mode is a hard failure: the harness does not fall back to a transformed migration. The harness copies the tracked Supabase project into a disposable runtime directory and assigns free host ports for the database and shadow database in that copy only. The tracked `supabase/config.toml` is never changed. In legacy mode, the exact diagnostic attempt and approved compatibility attempt run sequentially against that same isolated runtime, with a stop between attempts. After startup it verifies that the `user-backups` bucket exists exactly once and has `public = false`, and checks the four expected Storage policies for their command, authenticated role, and required bucket/UID predicates in `USING` and `WITH CHECK`. It also rejects extra `user_backups_*` policies.

## Pins

| Item | Value |
|---|---|
| Supabase CLI | `3.7.0` (`tool/rti-02/cli-pin.env`) |
| PostgreSQL major | `17` (`supabase/config.toml` `[db] major_version`) |
| Seed | Disabled for replay (`[db.seed] enabled = false`) |
| Runner | GitHub-hosted `ubuntu-latest` via `.github/workflows/rti-02-database-harness.yml` |

The workflow is intentionally **not** a required branch-protection check.

## Invocation

```bash
bash scripts/rti-02/install-cli.sh
bash scripts/rti-02/run-harness.sh
```

Manual pieces:

```bash
bash scripts/rti-02/assert-local-target.sh              # static checks
bash scripts/rti-02/assert-local-target.sh --require-db # live loopback + PG17 proof
bash scripts/rti-02/inventory-migrations.sh
bash scripts/rti-02/teardown.sh
```

## Safety

Destructive commands run only after `assert-local-target.sh --require-db` proves:

- CLI version equals the pin
- no hosted flags, production secrets, or `supabase/.temp/project-ref`
- `supabase status` database host is loopback
- live `SHOW server_version` is PostgreSQL 17
- a local Docker container publishes the inspected port

Project ref, CLI defaults, and absence of `supabase link` are not accepted as proof.

## Port isolation and failure classification

The initial PR #353 RTI-02 run (workflow run [50545527330](https://github.com/edar-dev/powercoach-studio/actions/runs/50545527330)) failed while Docker attempted to publish the default PostgreSQL host port `54322`, which was already in use. Both the exact diagnostic start and the compatibility start failed at container startup, before SQL replay/catalog verification. That run therefore provides no pass/fail evidence about migration compatibility.

The harness now reserves two distinct available host ports and writes them as `[db].port` and `[db].shadow_port` only in the temporary runtime copy. It records the selected ports in `runtime-ports.txt`. The local-target guard continues to verify the actual loopback database URL and Docker port publication before SQL checks. CI must pass on the updated commit before this change is considered validated.

Every Supabase CLI command that inspects or operates on the disposable stack must execute with the temporary runtime directory as its working directory. In particular, both `supabase migration list` invocations and `supabase db reset` must use the temporary project's port overrides; running a CLI command from the tracked repository root silently selects the default `54322` configuration. Workflow run [51671935375](https://github.com/edar-dev/powercoach-studio/actions/runs/51671935375) exposed this working-directory defect after the compatibility runtime had started. The harness now runs both migration-list commands from the disposable runtime directory. This is a harness correction only; a successful rerun is still required.

## Critical RLS disposable verification

After FND-01..FND-04 pass on the clean migration replay, `scripts/rti-02/run-critical-rls.sh` applies `supabase/harness/critical-rls-baseline-fixture.sql`, then `supabase/harness/critical-rls-target-state.sql`, and runs suites CRLS-BASELINE and CRLS-01..CRLS-12. The fixture is intentionally applied only after Foundation assertions, because FND-02 pins the six-table tracked catalog. These harness files are not production migrations. The PR #361 registry fails only for FND-01..04 and CRLS-BASELINE/CRLS-01..12. PR #360 suites are recorded as not applicable; CA-09 OUTBOX-02..07 are recorded as deferred and are never Pass on this branch. Disposable target-state Pass does not authorize hosted apply and does not close CA-02. See `docs/critical-rls-disposable-verification.md` and `docs/critical-rls-hosted-rollout-runbook.md`.

## Out of scope / Not Run by this harness

- Coach–Athlete tables, RPCs, RLS, grants
- pgTAP catalog/RLS assertion suites
- Independent-session Coach–Athlete races
- Hosted `migration repair`, `db push`, `supabase link`
- Production Critical RLS remediation

`scripts/rti-02/run-suites.sh` records those out-of-scope suites as **Not Run**.

## Execution evidence — 2026-12-19

This section records the completed GitHub Actions run for the exact harness commit. It supplements the invocation guide; it does not change the acceptance contract or promote unexecuted suites to Passed.

### Run identity

| Item | Evidence |
|---|---|
| Repository / PR | `edar-dev/powercoach-studio` / [PR #351](https://github.com/edar-dev/powercoach-studio/pull/351) |
| Workflow run | [50542357226](https://github.com/edar-dev/powercoach-studio/actions/runs/50542357226) — **Success** |
| Tested commit | `162b2cdf20b564ebb501c1579175b2b09bfec39f` |
| Evidence artifact | `17330934689` — `rti-02-evidence-a36d193a635c24993fe219b55404d009dc53ba99` |
| PostgreSQL runtime | `17.12` |
| Supabase CLI | `3.7.0` |
| Catalog fingerprint | `0f031c4ebc48015cb93f580e01880728821ceeaebde0e6b5d3565aded90320dd` |

### Acceptance classification

| Check | Result | Evidence / qualification |
|---|---|---|
| RTI02-AC-01 Baseline | **Passed** | RTI-01 baseline `3f3f2351ef26306a62c02735acdbd0ff5e8a216b` is an ancestor of current PR base `main` (`5e0fb43d5d96baa346ad1ffb014c136f1833a773`); GitHub compare reports 4 commits ahead, 0 behind. The complete intervening diff contains only `docs/coach-athlete-ca03-ca04-rti-implementation-package.md` and the addition of this RTI-02 task document—no application source, Supabase config or migration files changed. PR merge base: `ea2fc7590b863203c36a739ca4c6fb1493fa4206`; tested harness commit: `162b2cdf20b564ebb501c1579175b2b09bfec39f`. RTI-01 baseline and migration inventory remain applicable. |
| RTI02-AC-02 Inventory | Passed | Harness confirmed the expected seven tracked migration files. |
| RTI02-AC-03 CLI pin | Passed for this harness run | Pinned CLI 3.7.0 installed and verified against the harness pin/checksum. |
| RTI02-AC-04 Runtime | Passed | Live local server reported PostgreSQL 17.12. |
| RTI02-AC-05 Safety | Passed | Local-target guard passed; destructive operations targeted loopback `127.0.0.1:54322`. No hosted operation was performed. |
| RTI02-AC-06 Replay outcome/evidence | **Passed** | The acceptance criterion requires the clean replay outcome to be captured and, on failure, retained as blocker evidence; it does not require forcing a successful replay. The exact tracked replay result is separately **Blocked** (see below). |
| RTI02-AC-06 Approved compatibility replay | Passed | Approved temporary-copy transformation completed and the local stack started. This is not an exact replay. |
| RTI02-AC-07 Determinism | Passed for compatibility replay | Two clean compatibility replays produced the same catalog fingerprint shown above. |
| RTI02-AC-08 Harness | Passed for plumbing | Workflow and runner entrypoints exist. Schema-specific assertion suites remain Not Run. |
| RTI02-AC-09 CI isolation | Passed | GitHub-hosted run used a local disposable Supabase stack and synthetic fixtures; teardown is configured. |
| RTI02-AC-10 Evidence | Passed | Redacted artifact retains command/exit-code logs, replay classification, compatibility manifest/diff, catalog evidence and test summary. |
| RTI02-AC-11 Scope | Passed within reviewed PR scope | No Coach–Athlete schema/RPC implementation or tracked historical migration edit is included. |
| RTI02-AC-12 Status classification | Passed | Exact replay, compatibility replay and Storage checks are separately classified below. |

### Replay and Storage result

The AC-06 acceptance criterion is an evidence-and-disposition criterion, not a requirement to make every historical migration execute successfully under the local `postgres` role. The task explicitly permits a failed replay when the failure and blocker evidence are retained and historical migrations are left unchanged. Therefore AC-06 is **Passed as an evidence deliverable**, while the technical exact-replay result remains **Blocked**. This distinction does not waive the blocker or satisfy CA-02.

```text
exact_original_replay=blocked
compatibility_replay=passed
acceptance_equivalence=NOT_EQUIVALENT_TO_EXACT_TRACKED_REPLAY
storage_rls_preflight=passed
storage_policies=4_verified
coach_athlete_suites=Not Run
```

The compatibility manifest records:
- tracked migration SHA-256: `ca684c588097ca88f67420563666f872ccb4a27b714f28d777ad716f2c33acc7`;
- temporary transformed migration SHA-256: `fa39a4588f7d5dfd99a2d5e3c68f5ced688f3e57840b9a114d1ff493f1e7daa6`;
- exactly one `ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY` statement omitted from the temporary copy;
- `tracked_file_modified=false`.

Storage RLS preflight confirmed RLS was already enabled, and all four `user_backups_*` policies were found. Fixture application succeeded. Two distinct PostgreSQL sessions were observed and advisory-lock contention was demonstrated; this validates session plumbing only, not a Coach–Athlete concurrency suite.

### Explicitly Not Run

The artifact's `test-summary.txt` classifies the following as **Not Run**:
- pgTAP suite;
- catalog assertion suite (only baseline fingerprint capture/comparison ran);
- RLS/grants assertion suite;
- Coach–Athlete suite;
- concurrency suite (independent-session plumbing only);
- critical RLS suite.

### Readiness and disposition

**RTI-02 local harness/runtime plumbing and AC-06 evidence deliverable: Passed within the approved scope.**  
**Exact replay of the tracked migration set: Blocked (technical outcome).**  
**CA-02 / Coach–Athlete migration, security, concurrency and release readiness: Not established.**

The successful CI run does not satisfy CA-02, does not authorize RTI-03, and does not permit the exact replay blocker to be waived. The PR remains open and unmerged. No hosted Supabase target, production credential/data, remote migration repair or production mutation was used.
