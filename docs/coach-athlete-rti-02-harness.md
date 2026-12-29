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

## Mandatory suites and registry

`scripts/rti-02/run-suites.sh` runs, in this order: the full pgTAP set through `supabase test db` (result recorded as `pgtap_full`, never aborting the run), FND-01..FND-04, then `scripts/rti-02/run-ca34-suites.sh`, `scripts/rti-02/run-ca09-suites.sh` and `scripts/rti-02/run-final-verification.sh`, then the registry. The CA34 and CA09 suites run after FND-03 because pgTAP is installed only for that phase and dropped afterwards, so the function catalog FND-03 pins is never altered by test tooling.

| Suite ID | Source |
|---|---|
| CA34-SCHEMA | `supabase/tests/coach_athlete_schema.sql` |
| CA34-IDENTITY | `supabase/tests/ca34_identity.sql` |
| CA34-PRIVILEGE | `supabase/tests/ca34_rpc_privileges.sql` |
| CA34-INVITATION | `supabase/tests/ca34_invitation_lifecycle.sql` |
| CA34-ACCEPTANCE | `supabase/tests/ca34_acceptance.sql` |
| CA34-MAPPING | `supabase/tests/ca34_mapping_lifecycle.sql` |
| CA34-BLOCK | `supabase/tests/ca34_block.sql` |
| CA34-IDEMPOTENCY | `supabase/tests/ca34_idempotency.sql` |
| CA34-ATOMICITY | `supabase/tests/ca34_atomicity.sql` |
| CA34-CONCURRENCY | `scripts/rti-02/ca34-concurrency.py` (independent PostgreSQL sessions) |

Every CA34 suite writes `ca34-<id>.json` with status, executed tests, pass/fail counts, commit SHA, PR head SHA, PostgreSQL version, timestamps and covered test IDs, plus a sanitized log (and `ca34-<id>.tap` for pgTAP). `scripts/rti-02/foundation-suite-registry.py` evaluates FND-01..04 and the ten CA34 suites: a missing or duplicate suite is rejected, a Pass without consistent evidence is rejected, and Not Run, Fail, Blocked, missing, empty or invalid evidence keep `overall` non-green. `final-classification.txt` reports `foundation_suites`, `coach_athlete_suites` and `mandatory_suites_overall`. Results and traceability: `docs/coach-athlete-ca03-ca04-verification-matrix.md`.

### CA-09 suites

| Suite ID | Source |
|---|---|
| CA09-PRODUCER | `supabase/tests/ca09_producers.sql` |
| CA09-DELIVERY | `supabase/tests/ca09_delivery.sql` |
| CA09-INBOX | `supabase/tests/ca09_inbox.sql` |
| CA09-SECURITY | `supabase/tests/ca09_privileges.sql` |
| CA09-WORKER | `supabase/functions/_shared/notification_worker_test.ts` and `notification_worker_parity_test.ts`, on Deno pinned in `tool/rti-02/deno-pin.env` |
| CA09-CONCURRENCY | `scripts/rti-02/ca09-concurrency.py` (independent PostgreSQL sessions) |
| CA09-EDGE | `scripts/rti-02/ca09-edge.py` (the Edge Function through the local gateway) |

The artifacts use the CA34 format. The registry also requires the current commit, a retained log, and coverage of the contract tests CA09-T01..T15 by passing suites. CA09-T16 is the registry contract test in FND-04; CA09-T17 is the CA34 and Foundation regression set. A skipped or TODO test counts as a failure. CA09-EDGE takes about 80 seconds because it waits for the real 45-second timeout and 60-second lease.

### Final verification suites

After the CA09 suites, `scripts/rti-02/run-final-verification.sh` runs:

| Suite IDs | Source |
|---|---|
| OUTBOX-01..OUTBOX-08 | `scripts/rti-02/outbox-integration.py` |
| GOTRUE-01..GOTRUE-10 | `scripts/rti-02/gotrue-integration.py` |
| RLS-T01..RLS-T04 | `scripts/rti-02/critical-rls-baseline.py` |

Registry version 6 records all 43 suites and assigns ownership. Mandatory: FND-01..04, the ten CA34 suites, the seven CA09 suites, GOTRUE-01..10 and OUTBOX-01..08. RLS-T01..04 are deferred to PR #361: they must remain present and Blocked, cannot be marked Pass, and do not fail this gate. CRLS-BASELINE and CRLS-01..12 are not applicable here.

Each new suite writes a lowercase JSON artifact and log containing the test ID, user context, result, error code, final database state, commit SHA and runtime. The registry rejects stale commits and missing logs. Inside the mandatory set, Pass requires consistent evidence. Missing, skipped, Not Run, Fail, Partial or Blocked is not Pass. A failed full pgTAP run also fails the harness.

Gate dispositions:
- `pass`: a mandatory suite passed with retained evidence.
- `deferred`: a recorded suite owned by PR #361, still Blocked.
- `required-but-not-run`: a mandatory suite was Not Run.
- `failed`: a mandatory suite failed, or a deferred suite was missing, failed or not left Blocked.
- `not-applicable`: a suite owned by another PR and not executed here.

The default local GoTrue service auto-confirms email. For verification tests, the GoTrue suite starts a second container from the same GoTrue image on the same disposable database, with auto-confirmation disabled, and a local Mailpit container (`public.ecr.aws/supabase/mailpit:v1.31.3`). Both containers publish only on loopback and are removed afterwards. The tracked configuration and pinned database runtime are unchanged.

The concurrency suite opens separate `psql` backends per scenario. Session A runs its command inside an open transaction and parks on a gate advisory lock held by a third connection; session B starts only after A is observed parked and must be observed in a lock wait whose blocker (`pg_blocking_pids`) is A, otherwise the scenario fails as "no overlap". The gate is then released and commit order, both outcomes, final state, duplicates and deadlocks are asserted. Atomicity faults are triggers created and dropped inside a rolled-back pgTAP transaction; no migration contains a fault hook.

Local reproduction outside GitHub Actions needs Docker, the pinned CLI, a PostgreSQL client and the `postgresql-client` package (FND-01 reads its version); run `bash scripts/rti-02/run-harness.sh` with `RUNNER_TEMP` and `RTI02_EVIDENCE_DIR` set.

## SECURITY DEFINER protected-schema prerequisites

The user-facing RPCs are owned by `coach_athlete_owner` (`NOLOGIN NOBYPASSRLS`, PHY-05). That role has no USAGE on `auth`, `extensions` or `vault` and no CREATE on `public`; the migrations assert this and fail otherwise. On the pinned image `auth` and `vault` are owned by `supabase_admin` and `extensions` by `postgres`; the migration executor `postgres` holds USAGE on `auth` without grant option, so a GRANT to the function owner would be a warning-only no-op.

Protected-schema access therefore goes through five `postgres`-owned SECURITY DEFINER helpers with `search_path=pg_catalog`, typed signatures and EXECUTE granted only to `coach_athlete_owner`:

| Helper | Protected access | Requires on the executor (`postgres`) |
|---|---|---|
| `coach_athlete_auth_context()` → `(user_id, email, email_confirmed_at)` | `auth.uid()`, `auth.users` for the current subject only | USAGE on `auth`, EXECUTE on `auth.uid()`, SELECT on `auth.users` |
| `coach_athlete_generate_delivery_token()` → hex of 32 random bytes | `extensions.gen_random_bytes` | USAGE on `extensions` |
| `coach_athlete_encrypt_delivery_secret(text)` | `vault.decrypted_secrets`, `extensions.pgp_sym_encrypt` | USAGE on `vault` and `extensions`, SELECT on `vault.decrypted_secrets` |
| `coach_athlete_lock_customer(uuid, text)` | `public.coach_entities` row lock | owner-level access to `coach_entities` (bypasses its RLS) |
| `coach_athlete_resolve_verified_auth_user(text)` → `uuid` | `auth.users`: the single verified, non-deleted user of a normalized address, else NULL | USAGE on `auth`, SELECT on `auth.users` |

SHA-256 uses core `pg_catalog.sha256()`, which needs no schema privilege and is bit-identical to `extensions.digest(..., 'sha256')`. External provisioning: the Vault secret `coach_athlete_outbox_v1` (synthetic in the harness). Hosted Supabase is expected to run migrations as `postgres` with the same schema ownership, but no hosted database was inspected; hosted compatibility is not claimed until it is verified in an authorized environment.

## Out of scope / Not Run by this harness

- Hosted `migration repair`, `db push`, `supabase link`
- Hosted Supabase Auth flows; the CA34 suites use synthetic `auth.users` rows, and the separate GOTRUE suites use local GoTrue only
- Critical RLS remediation (separate gate); RLS-T01..T04 collect read-only baseline evidence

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
