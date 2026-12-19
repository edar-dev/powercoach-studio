# RTI-02 — Migration/Runtime Harness Task

**Status:** AUTHORIZED — PREPARATION AND HARNESS IMPLEMENTATION ONLY  
**Authorization:** Explicit Project Owner authorization recorded 2026-12-19 in D-04 of the CA-03/CA-04 RTI implementation package.  
**Parent package:** `docs/coach-athlete-ca03-ca04-rti-implementation-package.md`  
**Verification contract:** `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md`  
**Preflight evidence:** RTI-01 report supplied by the Project Owner; baseline was `3f3f2351`. Verify current `main` HEAD before work.

## 1. Objective

Prepare a reproducible, isolated, local-only Supabase/PostgreSQL runtime harness on GitHub-hosted Actions and establish whether the currently tracked migration baseline can be replayed and inspected safely. Produce retained, redacted evidence and a clear blocker report.

This task is infrastructure and verification-harness work. It is not Coach–Athlete feature implementation and does not establish migration or release readiness.

## 2. In scope

1. Inspect current repository HEAD, branch state, the seven tracked Supabase migration files, current Supabase config, existing workflows, dependency/lockfile conventions and repository instructions.
2. Verify the currently supported Supabase CLI release, changelog, CLI v3 migration notes and exact command/config behavior from official documentation and the selected CLI's `--help`. Treat CLI v3.7.0 only as the candidate recorded in CA-02 §12; do not assume it remains current or compatible.
3. Establish an exact, repository-controlled CLI pin only after a local compatibility smoke test; document the pin rationale and checksum/version verification mechanism.
4. Prepare minimal local Supabase configuration for PostgreSQL major 17 while preserving existing project configuration semantics. Validate config using the pinned CLI. Do not convert TOML to JSONC unless required and separately justified.
5. Add a dedicated GitHub Actions workflow using an ephemeral GitHub-hosted runner and local Supabase stack only. Do not require Supabase hosted credentials or secrets.
6. Add a fail-closed local-target guard before every destructive database command. Verify actual database host/target identity; a project ref or CLI default alone is insufficient proof.
7. Provide a deterministic synthetic fixture/bootstrap and teardown strategy. No production/copied data, real user records or secrets.
8. Run the existing tracked migration set against a clean disposable local database if and only if the local-only guard passes and the baseline is sufficiently understood. Capture migration replay outcome, migration ledger and a catalog baseline/fingerprint. A failed replay is evidence to diagnose, not permission to edit historical migrations or suppress errors.
9. Prepare the test-runner structure and documented invocation points for later catalog, RLS/grants, pgTAP and independent-session concurrency suites. Implement only harness plumbing needed by RTI-02; do not implement CA-03/CA-04 schema-specific assertions or feature SQL.
10. Retain redacted logs, exit codes, runtime manifest, migration inventory, catalog comparison and a concise evidence report tied to the exact commit.

## 3. Explicitly out of scope / prohibited

- Any CA-03/CA-04 tables, columns, indexes, constraints, functions, triggers, RPCs, RLS policies or grants.
- Any change to existing Coach/Customer persistence, normalized legacy tables, their grants or RLS.
- Any change to tracked historical migration SQL or migration history to make replay pass.
- `supabase link`, remote-target flags, `db push`, hosted `migration repair`, remote SQL, production project/branch creation, hosted Supabase mutation or deployment.
- Production credentials, production data, real Auth users or customer fixtures.
- Enabling email delivery, Vault production secrets or any production integration.
- Making the new workflow a required branch-protection check.
- Claiming CA-02, migration or release readiness based only on harness creation or a baseline replay.

## 4. Dependencies and stop conditions

- D-01 remains OPEN / UNKNOWN: external hard-delete actors and external writers to normalized `public.customers` are not ruled out. Do not infer their absence or modify those paths.
- The authoritative persisted source for Customer `isArchived` was not identified by RTI-01. Do not infer `false`; this remains a prerequisite before implementing Customer eligibility behavior.
- CA-01 migration-ledger/provenance constraints and the accepted `access_waitlist` historical exception must be respected. Do not perform or test hosted migration repair. If tracked migration replay encounters an unresolved ledger/provenance issue, stop and report it.
- If the selected CLI/config/runtime cannot be validated safely, stop before destructive commands and report exact versions, command output and blocker.
- If GitHub Actions permissions, runner capacity or local container support prevent execution, report Not Run/Blocked; do not substitute a hosted database.
- If a change would require broadening this task, changing product behavior or touching excluded tables, stop and request a separate decision.

## 5. Acceptance criteria

- **RTI02-AC-01 Baseline:** report exact current base commit SHA and verify whether RTI-01 evidence remains applicable.
- **RTI02-AC-02 Inventory:** record all tracked migration filenames and relevant Supabase config/workflow files; reconcile count with RTI-01's seven-file finding.
- **RTI02-AC-03 CLI pin:** exact CLI version is selected from current official release evidence, validated against repository config and actual `--help`, pinned consistently for local/CI, and verified in CI.
- **RTI02-AC-04 Runtime:** local PostgreSQL major 17 is verified from the running server; record image tag/digest and actual `server_version`.
- **RTI02-AC-05 Safety:** destructive commands are guarded by positive local-target verification; no hosted link, production URL or production secret is present or used.
- **RTI02-AC-06 Replay:** clean local replay outcome is captured. If it fails or cannot be run, retain the failure/blocker evidence and do not alter historical migrations to force success.
- **RTI02-AC-07 Determinism:** where replay succeeds, a second clean replay produces a comparable migration ledger/catalog fingerprint; differences are reported.
- **RTI02-AC-08 Harness:** workflow and documented runner entrypoints exist for future database suites; RTI-02 does not falsely mark future suites as implemented or passed.
- **RTI02-AC-09 CI isolation:** workflow runs on GitHub-hosted ephemeral infrastructure, uses only local Supabase and synthetic data, needs no production secrets, and always attempts teardown.
- **RTI02-AC-10 Evidence:** redacted runtime manifest, command/exit-code logs, migration inventory, replay/catalog result and test summary are retained and tied to the exact commit.
- **RTI02-AC-11 Scope:** diff contains no Coach–Athlete feature schema/RPC implementation, no unrelated persistence changes and no hosted/production operation.
- **RTI02-AC-12 Status:** report separately what is Designed, Implemented, Run, Verified, Blocked and Not Run. Do not mark CA-02 or migration readiness complete unless every applicable CA-02 gate is actually evidenced.

## 6. Required deliverables

- Pinned CLI/runtime setup and minimal local configuration, if validated.
- Dedicated local-only GitHub Actions database harness workflow.
- Fail-closed target guard and synthetic fixture/teardown support.
- Harness documentation and exact developer/CI invocation.
- RTI-02 evidence report with commit SHA, tool/runtime versions, migration inventory, commands, exit codes, replay/catalog outcome, retained artifact references, limitations and unresolved blockers.
- Implementation PR with a scope statement and explicit statement that no hosted/production target was accessed.

## 7. Recommended execution order

1. Read repository instructions and verify clean workspace/current `main` SHA.
2. Reconcile RTI-01 baseline and seven migration inventory.
3. Review current official Supabase changelog/docs and candidate CLI release; inspect exact CLI help.
4. Validate existing config without changing it; run a non-destructive CLI/config smoke test.
5. Design and implement the local-target guard before any reset/replay command.
6. Prepare pinned CLI install, local PostgreSQL 17 stack and synthetic fixtures.
7. Add workflow with guaranteed teardown and redacted artifacts.
8. Run the guarded local replay and capture evidence; repeat only if first replay succeeds.
9. Validate workflow behavior and inspect complete diff for scope/security.
10. Produce RTI-02 report and hand over any blockers; do not proceed to RTI-03 without a separate Project Owner selection.

## 8. Completion boundary

RTI-02 is complete only when its deliverables and acceptance criteria are evidenced. Completion prepares the runtime harness for later RTI tasks; it does not authorize RTI-03, feature schema implementation, hosted operations, migration acceptance or release.
