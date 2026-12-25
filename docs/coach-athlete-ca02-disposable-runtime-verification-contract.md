# CA-02 — Pinned Disposable Supabase Runtime and Database Verification Contract

**Status:** PARTIALLY IMPLEMENTED — RTI-02 local runtime, exact migration replay and Storage checks verified; full CA-02 verification remains OPEN  
**Target compatibility:** PostgreSQL 17; Supabase project currently reports PostgreSQL 17.6.1.063  
**Related:** `docs/coach-athlete-ca01-ca02-environment-readiness.md`, `docs/coach-athlete-ca03-ca04-implementation-contract.md`, `docs/supabase-critical-rls-remediation-plan.md`

## 1. Purpose and non-goals

This document specifies the reproducible local database environment and verification contract needed before physical Coach–Athlete implementation and the Critical RLS remediation.

It does not create migrations, modify `supabase/config.toml`, add test files, install packages, start Docker, reset databases, run SQL, or change the connected Supabase project. Those are implementation tasks requiring a separately started implementation phase.

**Production must never be used for reset, migration replay, destructive fixtures, RLS impersonation or concurrency testing.**

## 2. Environment decisions and pins

### 2.1 PostgreSQL major

- Pin local PostgreSQL major to **17**, matching the inspected remote project.
- Add/validate the Supabase config `[db]` major-version declaration only during implementation, after checking the exact selected CLI's supported config schema.
- The exact PostgreSQL patch/container image is controlled by the pinned Supabase CLI's local stack definition. Record the resolved image tag and digest in CI logs and the runtime manifest.
- A major-version match alone is insufficient: record actual local `server_version` and compare it with the intended compatibility range.

### 2.2 Supabase CLI

**Selected RTI-02 pin:** Supabase CLI `3.7.0`, recorded with release tag and platform checksums in `tool/rti-02/cli-pin.env`. The GitHub Actions harness installs this exact release and verifies its checksum/version before execution. PostgreSQL major `17` is declared in `supabase/config.toml`.

The RTI-02 evidence records the runner's Docker version and the live PostgreSQL server version. The Docker engine is not independently version-pinned; the runner-provided version is captured as execution evidence. The resolved PostgreSQL image tag/digest is not currently retained as a separate pinned artifact and remains an evidence-hardening item.

Do not replace the exact CLI pin with a floating `latest` tag, unpinned `npx` invocation or implicit global installation.

### 2.3 Runtime prerequisites

- Docker Engine/Desktop version supported by the selected Supabase CLI.
- A disposable local Supabase stack isolated from the linked production project.
- No production service-role key, database password or production Auth credentials in local test configuration.
- Synthetic Auth users and synthetic fixtures only.
- Test teardown must stop and remove the disposable stack/volumes after evidence collection; retained artifacts must exclude secrets and personal data.

## 3. Repository configuration contract

The current `supabase/config.toml` now declares PostgreSQL major `17` and disables database seeds for migration-only replay. The exact Supabase CLI pin is maintained separately in `tool/rti-02/cli-pin.env`. RTI-02 applies ephemeral host-port overrides only to a temporary copy of the Supabase project; it does not rewrite the tracked configuration.

Implementation must:

- Preserve the existing project ref and deployed function JWT semantics.
- Add only configuration required for deterministic local PostgreSQL 17 operation.
- Define seed behavior explicitly; do not seed real or copied production rows.
- Avoid changing production Auth redirect URLs, Storage settings or Edge Function deployment configuration as a side effect of local test setup.
- Keep local-only values out of production deployment workflows.
- Document how a developer proves the CLI is operating against the local stack and not the linked remote project.

A local environment guard must fail closed if the target database host is not loopback/local or if a production project ref/credential is detected in a destructive test command.

## 4. Migration replay contract

The bounded clean replay baseline is now established for the seven tracked migrations: the `access_waitlist` ledger gap is an accepted historical exception, the `coach_entities_customer_maximal` migration identity was aligned to the observed remote version, and the RTI-02C Storage migration correction is merged. This does not close the separate normalized-table provenance investigation or certify full remote schema parity.

Required sequence in the disposable environment:

1. Start Docker and verify the selected CLI version.
2. Start the local Supabase stack using the pinned CLI.
3. Verify local database identity, PostgreSQL major and that no remote project is linked as the command target.
4. Capture an empty-database baseline.
5. Apply the complete approved tracked migration set from an empty database using the selected CLI's documented reset/replay workflow.
6. Fail on any SQL error, duplicate object, missing dependency or unexpected warning classified as blocking.
7. Capture the resulting schema catalog, migration ledger, grants, RLS policies, functions, triggers, extensions and Storage metadata.
8. Compare against the expected repository baseline and reviewed exception register.
9. Repeat reset/replay from a clean state and require deterministic results.
10. Tear down the disposable environment.

Do not silently skip a migration to obtain a green reset. Do not mark an unresolved migration as applied in local history merely to bypass a failure. Any baseline exception must be explicit, reviewed and represented in the fixture/replay contract.

## 5. Database test architecture

Use **pgTAP** for deterministic SQL/catalog/RLS assertions where supported by the pinned local Supabase stack. Use a separate shell/integration harness with at least two independent PostgreSQL sessions for lock ordering, race and transaction atomicity tests. A single pgTAP transaction cannot establish independent-session concurrency correctness.

Keep tests isolated by concern:

| Suite | Location (proposed) | Responsibility |
|---|---|---|
| Migration/catalog baseline | `supabase/tests/` | Expected tables, columns, constraints, indexes, functions, triggers and migration state |
| RLS/grants | `supabase/tests/` | Role privileges, policy definitions, anon denial, owner isolation and service-role access |
| Coach–Athlete constraints | `supabase/tests/` | Composite identity/FKs, uniqueness and lifecycle constraints |
| Invitation acceptance | `supabase/tests/` + integration runner | Atomic success/rejection outcomes and idempotency |
| Concurrency | `test/integration/supabase/` or equivalent documented harness | Independent-session races and lock-order behavior |
| Critical RLS regression | `supabase/tests/` | Three-table remediation contract and current `coach_entities` regression |

Exact file names and test harness dependencies are implementation details to settle after CLI compatibility is established; do not create empty placeholder suites.

## 6. Required verification suites

### 6.1 Migration and catalog integrity

- Complete reset/replay succeeds from an empty database.
- A second reset/replay produces the same catalog fingerprint.
- Migration history equals the approved tracked migration baseline.
- Expected schema objects and their definitions match reviewed snapshots.
- No unexpected tables, policies, grants, triggers, functions, extensions or schema changes appear.
- All SQL functions have reviewed owner, volatility, SECURITY INVOKER/DEFINER posture and EXECUTE grants.
- No secrets or production data are required for test execution.

### 6.2 Critical RLS remediation

Implement every assertion in `docs/supabase-critical-rls-remediation-plan.md`:

- `custom_exercises`: RLS enabled; anon denied; authenticated owner CRUD only; forged owner INSERT and owner reassignment UPDATE rejected; service-role access retained.
- `audit_events` and `idempotency_records`: RLS enabled; anon/authenticated denied; trusted service-role access retained.
- Existing rows, PK/FK/index definitions and ownership preserved.
- Current Flutter custom-exercise path through `coach_entities` remains unchanged.
- No unrelated table's ACL, policy or RLS flag changes.

The test suite must distinguish permission errors, RLS violations and zero-row updates/deletes; a zero-row result is not proof of a successful mutation.

### 6.3 Coach–Athlete physical contract

The implementation test suite must translate the logical contract and scenarios into executable assertions, including:

- Auth-linked Athlete identity uniqueness; no email/name/phone profile matching.
- Pending invitation has no AthleteProfile FK or Customer–Athlete mapping FK.
- Immutable invitation Coach, Customer and normalized recipient context.
- Acceptance requires a currently verified Auth email matching `lower(trim(email))`.
- Customer ownership/state is revalidated before profile resolution.
- Customer mapping is created only during verified acceptance.
- Exact mapping reuse and archived mapping reactivation follow the approved contract.
- At most one non-archived mapping for a Coach/Athlete across Customer rows.
- At most one Active Coach–Athlete relationship per Athlete.
- PD-UX-04 competing invitations: first valid acceptance wins; same-normalized-email Pending competitors are invalidated atomically.
- PD-UX-06 Customer unavailable/not Coach-owned: invitation group invalidated, with no profile/mapping/relationship side effects.
- PD-UX-07 already-Active relationship: acceptance rejected and same-email Pending group invalidated, with existing relationship unchanged.
- Retry/idempotency and privacy-safe responses match the CA-03/CA-04 contract.
- Audit/outbox intent participates in the same transaction boundary where specified.

No tests may use real user/customer records or assume email provider alias folding.

### 6.4 Independent-session concurrency

At minimum, test these races with two or more independent DB sessions and deterministic barriers:

| Race | Required invariant |
|---|---|
| Two Coach invitations for same normalized email accepted concurrently | At most one winning acceptance; all same-email Pending competitors invalidated atomically |
| Same invitation accepted twice | One committed outcome; retry returns privacy-safe idempotent result |
| Two invitations resolve to same Auth-linked Athlete while Active relationship exists | No second Active relationship; PD-UX-07 group outcome holds |
| Competing mapping creation for same Coach/Athlete | Unique non-archived mapping invariant holds |
| Customer deleted/ownership changed while acceptance begins | Transaction observes authoritative state; PD-UX-06 outcome is atomic |
| Acceptance transaction fails after intermediate writes | No partial profile link, mapping, relationship, invitation transition or outbox intent |
| Two transactions acquire overlapping resources | No deadlock under the documented global lock order |

Each test must record session IDs, transaction boundaries, barriers, expected result and actual result. A sequential unit test is not a substitute for this suite.

## 7. CI contract

Add a separate database workflow after the local runtime and migration baseline are pinned and replayable.

Trigger:
- Pull requests to `main` when `supabase/**`, database test harness files, the CLI pin/lockfile or database workflow change.
- Push to `main` for the same paths.
- Manual dispatch may be included for controlled re-runs.

Jobs:
1. Checkout exact commit.
2. Install exact pinned Supabase CLI and verify checksum/version.
3. Install/start supported Docker runtime.
4. Start clean local Supabase stack.
5. Verify PostgreSQL major/image identity and local-only target guard.
6. Run clean migration reset/replay.
7. Run pgTAP/catalog/RLS suites.
8. Run independent-session integration/concurrency tests.
9. Upload redacted logs, catalog diff and test summary.
10. Tear down stack even on failure.

The workflow must not require production Supabase secrets or connect to the production project. CI must fail on migration replay errors, test failures, unexpected catalog drift, skipped mandatory suites or failed teardown. Do not make the job a required branch-protection check until it has been stable and its check name is intentionally adopted.

## 8. Test data and security constraints

- Generate deterministic synthetic UUIDs and records.
- Use at least two Auth identities for owner isolation and concurrency.
- Create fixtures through supported local Auth/database setup, not by copying production rows.
- Never commit service-role secrets, database passwords, access tokens or production URLs with credentials.
- Do not print JWTs, passwords or full connection strings in CI logs.
- Do not disable RLS to make fixtures easier.
- Do not grant broader privileges to test roles than the contract requires.
- Ensure test cleanup is scoped to the disposable database.
- Keep test failure diagnostics free of personal data.

## 9. Commands and version-specific validation

The implementation owner must discover and validate exact flags using the selected pinned CLI's `--help` output before scripting. The intended command sequence is conceptually:

```bash
supabase --version
supabase start
supabase status
supabase db reset
supabase test db
supabase stop
```

These are command families for the workflow, not an assertion that the current installed CLI supports identical flags or that any command has been run. Add explicit non-production guards around reset/test commands. Capture command output and exit codes.

## 10. Implementation work packages

| ID | Work package | Deliverable | Acceptance |
|---|---|---|---|
| ENV-01 | CLI/runtime selection | Exact CLI pin, supported Docker requirements, PG17 image identity | Same versions local and CI |
| ENV-02 | Local Supabase config | Minimal deterministic local config and synthetic seed strategy | Local-only guard passes |
| ENV-03 | Migration baseline | Reconciled tracked migration set and clean reset/replay | Two clean replays match |
| ENV-04 | Catalog/RLS suite | Executable pgTAP/catalog tests | All positive and negative checks pass |
| ENV-05 | Coach–Athlete DB suite | Constraint, acceptance and lifecycle tests | Contract matrix passes |
| ENV-06 | Concurrency harness | Independent-session runner and race fixtures | All required races deterministic and pass |
| ENV-07 | CI workflow | Database validation workflow | No production secrets/network dependency |
| ENV-08 | Evidence package | Version manifest, logs, catalog diff, test report | Reproducible evidence attached to implementation PR |

## 11. Definition of Done

CA-02 is closed only when:

- [ ] Supabase CLI is pinned exactly and consistently in local and CI.
- [ ] PostgreSQL major 17 is explicit; resolved image and server version are recorded.
- [ ] Docker/runtime prerequisites and local-only safety guard are documented and tested.
- [ ] A clean database can be reset and all approved migrations replayed from zero.
- [ ] Two independent clean replays produce the same expected catalog and ledger.
- [ ] Executable catalog and RLS tests pass, including the three Critical remediation tables.
- [ ] Coach–Athlete schema and acceptance contract tests pass.
- [ ] Independent-session concurrency tests cover the specified races and atomicity outcomes.
- [ ] CI runs the same pinned runtime and tests without production credentials.
- [ ] Logs and artifacts are redacted and reproducible.
- [ ] No test has been represented as passing unless its execution evidence is retained.

**Current result:** the runtime and verification design is complete enough to begin implementation. CA-02 remains OPEN until the runtime, migrations, tests and CI are actually created and executed. No runtime, migration, test or workflow has been created or run as part of this document.

## 12. Current CLI compatibility and migration-repair findings — 2026-12-18

This section records a documentation/release-note check performed after CA-01 established the exact remaining ledger discrepancy. It supersedes the earlier instruction to choose an unspecified CLI version, but it does not claim that a runtime has been installed or tested.

### 12.1 Candidate CLI pin

The latest stable release verified for this assessment is **Supabase CLI v3.7.0**, released 2026-12-17. Do not select the v3.8.0 beta or v4.0.0 prerelease for the baseline runtime.

Candidate pin for the disposable-runtime experiment:
- Supabase CLI: **3.7.0 stable** (candidate; pin only after local compatibility smoke test).
- PostgreSQL major: **17**, matching the remote project's reported PostgreSQL 17.6.1.063.
- Docker-compatible local container runtime: exact version to be captured from the actual implementation host.
- Local PostgreSQL image tag/digest and actual server_version: capture from the running stack; do not infer them from the remote patch version.

The official release page reports v3.7.0 as stable and the 2026-12-17 release. The v3.8.0 and v4.0.0 tracks visible on the same release page are prereleases and are not candidates for this baseline.

### 12.2 CLI v3 migration/configuration blocker

The tracked repository currently contains supabase/config.toml, with project ref, Auth redirect URLs, API enablement, Storage vector setting and Edge Function JWT settings. It has no [inbucket] section, so the specific legacy-inbucket failure called out in the CLI v3 migration guide is not present.

The current official Config file formats documentation clarifies that existing config.toml projects continue to work in CLI v3; config.jsonc is the default created by supabase init from CLI 3.4.0 onward, not a mandatory replacement. CLI 3.1.0+ reads both formats, and CLI 3.2.0+ provides config validate and config convert.

**Required before pin adoption:** validate the existing TOML with the selected CLI's config validate command and compare effective local settings against the tracked file. Conversion to JSONC is optional and is not required for v3.7.0. If conversion is chosen later, preserve Auth/API/Storage/Edge Function semantics and review the diff. Do not push config to any linked project as part of this preflight.

### 12.3 CLI v3 target semantics

The CLI v3 changelog states that database commands now default to the local stack and hosted operations require explicit remote targeting/confirmation. It specifically calls out changes to db push, db pull, db dump, migration list, type generation and Storage commands.

For this project:
- All reset/replay/test commands must explicitly target local.
- No supabase link is required for the local clean-replay phase.
- The implementation harness must reject any target that is not loopback/local before destructive commands.
- Do not use db reset --linked or any remote-target equivalent in CA-02.
- Do not rely on CLI defaults. Capture exact v3.7.0 --help output for every command in the evidence bundle.
- The local config's project_id string is not proof of a remote connection, but should be treated as a sensitive routing hint in scripts; destructive tests must still assert the actual database host/target.

### 12.4 migration repair semantics and testability

The official CLI reference defines the command shape as supabase migration repair [version] --status applied and states that it inserts a migration-history row without running migration SQL. This is the intended operation for the missing access_waitlist history entry, not db push.

Important distinction:
- The official reference describes migration repair as repairing remote migration history and requires a linked project. The current CLI reference does not document a local target or a --db-url override for this command. The v3 migration guide changes local/remote defaults for several database commands, but does not list migration repair among them.

**Current evidence-based conclusion:** treat migration repair as a hosted-project mutation, not as a local-stack command. The local disposable runtime can validate the intended ledger-only state transition using a synthetic fixture, but cannot by itself prove the CLI's hosted command invocation. End-to-end CLI validation requires a separate throwaway hosted Supabase project linked as the target. Do not create a hosted project/branch or incur cost without the Project Owner's explicit cost/target decision. Capture v3.7.0 --help before any such test; do not guess target flags.

### 12.5 CA-01 waitlist repair candidate

Candidate command shape from the official CLI reference (not approved to run):

    supabase migration repair 20261012120000 --status applied

The actual v3.7.0 target flags, confirmation behavior and link requirements must be verified from its own help output. Do not append guessed flags. Do not run it against project owtkzvphhapjdfibmebl without separate explicit authorization.

Acceptance for the eventual isolated test:
1. Start from a disposable database whose public.access_waitlist schema already matches the migration's post-state.
2. Confirm its migration history lacks 20261012120000.
3. Capture a schema/catalog fingerprint before repair.
4. Execute the supported repair operation only against the isolated target.
5. Confirm the ledger row is added with the intended version/name and no migration SQL is executed.
6. Compare the post-repair catalog fingerprint with the pre-repair fingerprint; it must be identical.
7. Confirm no application data, grants, RLS policies, functions, triggers or unrelated ledger rows changed.
8. Repeat from a fresh fixture and retain command/version/output evidence.

Because the current official CLI reference describes this command as a remote-history repair requiring a linked project, keep command-level validation blocked until an isolated hosted Supabase target is explicitly approved. The local fixture validates the expected ledger-only state transition but does not prove the CLI invocation.

### 12.6 Current disposition

- CLI v3.7.0 is the stable candidate, not yet adopted.
- Existing config.toml remains supported by CLI v3; it has no legacy [inbucket] section. Validate it with the pinned CLI; JSONC conversion is optional and has not been performed.
- PostgreSQL 17 remains the target major; exact local image and patch are not yet established.
- The official repair command is confirmed to insert a remote ledger row without replaying SQL; the CLI reference requires a linked project and does not document local targeting. Exact v3.7.0 help/confirmation behavior remains unverified.
- No Docker stack, runtime, CLI, test, migration or CI workflow has been created or executed.
- No Supabase project or branch has been created and no cost has been incurred.

**CA-02 remains OPEN.** The next implementation action, when separately authorized, is the v3.7.0 config/help smoke test and disposable local stack. The waitlist production ledger repair remains separately gated.


**Official references checked**
- [Supabase CLI v3.7.0 release](https://github.com/supabase/cli/releases/tag/v3.7.0)
- [Supabase CLI v3 migration guide](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3)
- [Supabase config file formats](https://supabase.com/docs/guides/local-development/cli/config-formats)
- [Supabase migration repair CLI reference](https://supabase.com/docs/reference/cli/supabase-migration-repair)


## 13. Execution-environment preflight — 2026-12-18

A tool-host preflight was performed before attempting runtime creation:

| Capability | Observed in the current execution host | Result |
|---|---|---|
| Supabase CLI | `supabase` executable not installed / not on PATH | Blocked |
| Docker CLI/daemon | `docker` executable not installed / not on PATH | Blocked |
| Repository checkout | No PowerCoach repository working tree mounted in the execution host | Blocked |
| Local PostgreSQL/Supabase stack | Cannot be started without Docker-compatible runtime | Not run |
| Migration replay / pgTAP / concurrency tests | No local stack or test runner | Not run |

This is an execution-environment limitation, not evidence of a repository migration failure. Do not mark any test as failed or passed when it was not run.

### 13.1 Verified command semantics from current official Supabase documentation

The current official CLI reference describes:

- `supabase db reset` as a destructive reset of the **local** database, followed by replay of local migrations.
- `supabase migration repair [version] ... --status applied` as an operation that inserts a migration-history record without executing migration SQL.
- `supabase migration repair` as a repair of the **remote** migration history requiring a linked project.
- `supabase migration list` as a comparison of local migration filenames/timestamps with the remote `supabase_migrations.schema_migrations` history.

Official references:
- [Local db reset](https://supabase.com/docs/reference/cli/supabase-db-reset)
- [Migration repair](https://supabase.com/docs/reference/cli/supabase-migration-repair)
- [Migration list](https://supabase.com/docs/reference/cli/supabase-migration-list)
- [Local development workflow](https://supabase.com/docs/guides/local-development/cli-workflows)

The candidate command shape for the waitlist repair is:

```bash
supabase migration repair 20261012120000 --status applied
```

This command has **not** been run. It is not a local-stack command according to the current CLI reference. Do not run it against the production project as part of CA-02. Exact behavior for the selected pinned CLI must still be confirmed by its own `--help` output and, if end-to-end CLI testing is required, a separately approved throwaway hosted Supabase project.

A local synthetic test may independently validate the expected ledger-only row insertion and unchanged catalog, but it does not prove that the hosted CLI command targets the intended database. The disposable hosted target is a separate cost/authorization decision; do not create a project or branch without explicit approval of the target and any charge.

### 13.2 CA-02 execution status

- CLI v3.7.0 remains a candidate pin from the release review; it is not installed or adopted in this environment.
- Existing `supabase/config.toml` has not been changed. Its current Auth/API/Storage/Edge Function settings must be preserved and validated using the selected CLI.
- PostgreSQL major 17 remains the target; no local server/image version was observed.
- No Docker stack, local config change, migration replay, pgTAP test, concurrency test, CI workflow or hosted test project was created or executed.
- No production credentials were read or used.

**CA-02 remains OPEN.** The contract is specified, but runtime evidence cannot be generated in the current execution host. The next actionable prerequisite is a development environment with Docker-compatible runtime, the repository checkout and the selected Supabase CLI; alternatively, an explicitly approved isolated hosted test project may be used for the remote-only migration-repair command test.

## 14. Constrained-environment disposition and implementation handover — 2026-12-18

This section supersedes the statements in §§11–13 that make access to a Docker host or a separately approved hosted test project the next prerequisite for continuing the **preparation** work.

### 14.1 Confirmed project constraint

The Project Owner has confirmed that neither of the previously proposed execution options is available:
- no separate development host with Docker-compatible runtime, repository checkout and Supabase CLI;
- no separately approved disposable hosted Supabase project/branch, including any associated cost.

Do not continue requesting or assuming either facility as a prerequisite to completing this documentation handover. Do not install tools, create infrastructure, create a hosted project/branch or incur costs.

### 14.2 Revised CA-02 disposition

| Area | Disposition | Meaning |
|---|---|---|
| Runtime/test design | Complete | The required versions, replay contract, test suites, safety controls, CI expectations and evidence package are specified in this document. |
| Host preflight | Blocked by project constraints | The available host cannot run Docker/Supabase CLI and has no repository checkout. |
| Runtime execution | Not run | No replay, pgTAP, catalog, RLS or independent-session concurrency result exists. |
| Implementation handover | Ready with an explicit execution gate | Implementation planning may proceed; this document is the test contract. |
| Database change acceptance | Blocked pending evidence | No new database migration/schema change may be accepted as verified or released until the applicable runtime suites have been executed in a suitable authorized environment and evidence retained. |
| Hosted migration repair | Not validated / not authorized | Do not run the waitlist repair command against production. The historical-exception versus ledger-repair decision remains open under CA-01. |

**CA-02 status: PREPARATION COMPLETE — RUNTIME VERIFICATION DEFERRED TO AN AUTHORIZED IMPLEMENTATION ENVIRONMENT.**

This status does not mean runtime tests passed, that PostgreSQL compatibility was demonstrated, or that the migration set is replayable. Use the explicit statuses `Designed`, `Not run`, `Blocked` and `Verified` in downstream reports; never promote a designed or blocked check to Verified.

### 14.3 Handover requirements

The implementation owner must treat §§2–10 and the verification cases referenced by CA-03/CA-04 as the acceptance contract. When an authorized execution environment becomes available as part of implementation:
1. Check out the exact PR commit and record its SHA.
2. Select and pin the CLI only after validating the candidate v3.7.0 against the repository's existing config and supported command help. The candidate is not an adopted pin.
3. Run only against an explicitly local disposable stack for reset/replay, catalog, RLS and concurrency suites. Verify target identity before every destructive command.
4. Retain the CLI/runtime version manifest, command/exit-code log, replay result, catalog comparison, complete test summary and redacted concurrency evidence.
5. Keep the database change blocked if the clean replay, mandatory suites or target-safety checks cannot be completed.
6. Treat any hosted `migration repair` test as a separate authorization decision. No production repair is implied by successful local tests.

If no suitable authorized execution environment becomes available, the database runtime gate remains visibly open; the team must not waive it by assertion or substitute static review for execution evidence.

### 14.4 CA-01 dependency remains separate

The missing `access_waitlist` migration-history row is not resolved by this CA-02 disposition. The Project Owner must still decide between a formally documented historical exception and a separately authorized ledger-only production repair. Neither option is selected here. The migration SQL must not be replayed against production.

No runtime, CLI, configuration, migration, test, workflow, project or branch was created or executed by this disposition. No Supabase remote mutation occurred.

## 15. GitHub-hosted disposable runtime — viable execution route — 2026-12-18

This section supersedes the earlier assumption in §§13–14 that CA-02 runtime execution necessarily requires the Project Owner's local Docker host or a separately created hosted Supabase project.

### 15.1 Evidence that the route is available

Repository inspection confirms:
- The repository is public (`private = false`).
- Existing `.github/workflows/flutter-ci.yml` already uses `runs-on: ubuntu-latest`.
- GitHub Actions has executed PR #347's existing Flutter CI workflow; Actions is enabled for this repository.
- GitHub documents that a job using `ubuntu-latest` receives a fresh GitHub-hosted VM and that standard runners for public repositories are free and unlimited.
- Supabase officially documents running database tests in GitHub Actions using a local Supabase stack, the CLI and `supabase test db`.
- Supabase local development uses a container runtime; the GitHub-hosted runner supplies the ephemeral execution host. Supabase recommends at least 7 GB RAM for the full local stack; the documented standard `ubuntu-latest` runner has 16 GB RAM.

Official references:
- GitHub-hosted runners: https://docs.github.com/en/actions/how-tos/manage-runners/github-hosted-runners/use-github-hosted-runners
- GitHub-hosted runner specifications: https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- Supabase automated testing with GitHub Actions: https://supabase.com/docs/guides/deployment/ci/testing
- Supabase local development: https://supabase.com/docs/guides/local-development
- Supabase testing and linting: https://supabase.com/docs/guides/local-development/cli/testing-and-linting

### 15.2 Proposed execution model

Use a dedicated database-verification GitHub Actions workflow on `ubuntu-latest`:
1. Checkout the exact PR commit and record its SHA.
2. Install the exact pinned Supabase CLI candidate after validating v3.7.0 compatibility and command help.
3. Assert that no hosted project link, production URL or production secret is present.
4. Start the local Supabase stack only; do not pass remote flags or link a project.
5. Capture local target identity and PostgreSQL server version.
6. Run a clean migration reset/replay against the local stack.
7. Run catalog, grant, RLS and pgTAP suites.
8. Run the independent-session concurrency harness against the same local PostgreSQL instance.
9. Upload redacted logs, test summary and catalog evidence.
10. Stop the local stack; GitHub decommissions the VM after the job.

No Supabase hosted project, branch, project reference, service-role secret or production credential is required. The accepted `access_waitlist` historical exception removes the need to test or execute hosted `migration repair`; the local replay simply applies the tracked migration to a clean disposable database.

### 15.3 Safety and scope controls

- The workflow must never run `supabase link`, `--remote`, `db push`, `migration repair` or any command targeting a hosted project.
- Do not provide production Supabase secrets to the job.
- Assert the database target is loopback/local before reset, migration replay or tests.
- Use only synthetic Auth users and synthetic fixtures.
- Do not include production data or secrets in artifacts.
- Keep this workflow separate from Flutter CI initially; do not make its check required until stable and intentionally adopted.
- Keep independent-session concurrency tests as a distinct mandatory suite; pgTAP alone is not a concurrency proof.

### 15.4 Current status and authorization boundary

**Superseded by §16.** The GitHub-hosted execution route is now implemented for the bounded RTI-02 migration/runtime and Storage verification scope. The workflow and harness results are recorded in §16. The broader CA-02 suites remain unimplemented or Not Run; this section must not be read as the current status.


## 16. Execution evidence and remaining CA-02 work — 2026-12-25

This section supersedes earlier statements in this document that the runtime, CLI pin, migration replay or database workflow have not been created. It does **not** supersede the full Definition of Done in §11.

### 16.1 Implemented and verified baseline

The following bounded infrastructure and replay work is present on `main`:

- **Runtime:** dedicated GitHub Actions workflow `.github/workflows/rti-02-database-harness.yml`, using a fresh `ubuntu-latest` runner and a disposable local Supabase stack. It uses no hosted Supabase secrets and does not link a remote project.
- **CLI:** exact Supabase CLI `3.7.0` pin and platform checksums in `tool/rti-02/cli-pin.env`; installer and harness verify the selected version.
- **PostgreSQL:** major version `17` is declared in `supabase/config.toml`; seed execution is disabled for migration replay.
- **Isolation:** the harness copies the tracked Supabase project into a temporary runtime directory, assigns free database/shadow host ports in that copy, and leaves tracked configuration unchanged. A local-target guard runs before destructive or database-verification commands.
- **Replay:** the corrected seven-migration tracked set was applied without transformation or skipped migrations. Two clean exact replays produced identical catalog fingerprints.
- **Storage verification:** the harness verifies `storage.objects` RLS is enabled, exactly one private `user-backups` bucket exists, and the four expected owner-folder policies have the expected command, authenticated role and bucket/UID predicates.
- **Evidence and teardown:** redacted evidence is uploaded and the disposable stack is stopped/removed, including on failure.
- **Independent-session plumbing:** two PostgreSQL sessions and advisory-lock contention are demonstrated. This is infrastructure plumbing only, not a Coach–Athlete concurrency acceptance suite.

Evidence:
- **RTI-02 run #27:** [51674358338](https://github.com/edar-dev/powercoach-studio/actions/runs/51674358338) — exact tracked replay and Storage verification passed on the corrected migration.
- **RTI-02 run #28:** [51675500494](https://github.com/edar-dev/powercoach-studio/actions/runs/51675500494) — final PR-head rerun passed, including local-only harness, evidence upload and teardown.
- **Flutter CI #959:** [51675500541](https://github.com/edar-dev/powercoach-studio/actions/runs/51675500541) — passed independently; it is not a substitute for the database suites below.
- **RTI-02 evidence artifact:** [redacted evidence](https://github.com/edar-dev/powercoach-studio/actions/runs/51674358338/artifacts/17804551027).

### 16.2 Work-package status

| Work package | Current status | Evidence / remaining gap |
|---|---|---|
| ENV-01 CLI/runtime selection | **Partially verified** | CLI 3.7.0 pin/checksum and PostgreSQL 17 verified in CI. Docker version is recorded, not pinned; resolved PostgreSQL image tag/digest should be retained explicitly. |
| ENV-02 Local Supabase config | **Verified for RTI-02 scope** | PostgreSQL 17, seed disabled, temporary port isolation and local-target guard are in place. No production config was changed. |
| ENV-03 Migration baseline | **Verified for bounded tracked set** | Seven migrations replay exactly; two clean runs have matching catalog fingerprints. This is not a claim of full remote schema parity. |
| ENV-04 Catalog/RLS suite | **Partial** | Storage RLS, bucket and four Storage policies are asserted. General catalog assertion suite and broad grants/RLS suite are Not Run. |
| ENV-05 Coach–Athlete DB suite | **Not Run** | No executable Coach–Athlete schema/acceptance suite is implemented or claimed as passed. |
| ENV-06 Concurrency harness | **Plumbing only** | Independent sessions and advisory-lock contention are demonstrated; the required Coach–Athlete race/atomicity matrix is Not Run. |
| ENV-07 CI workflow | **Partial** | RTI-02 local harness workflow exists and passes. It does not yet execute the full pgTAP, Critical RLS, Coach–Athlete or concurrency suites. |
| ENV-08 Evidence package | **Partial / baseline evidence retained** | Runtime manifest, replay classification, catalog fingerprints, redacted artifacts and workflow results exist. Complete evidence for the unimplemented suites does not exist. |

The harness explicitly records the following as **Not Run**: pgTAP suite, general catalog assertion suite, general RLS/grants suite, Coach–Athlete suite, concurrency acceptance suite and Critical RLS suite. Do not infer completion from a successful RTI-02 workflow.

### 16.3 Remaining CA-02 gates

CA-02 remains **OPEN** until the applicable Definition of Done in §11 is satisfied. Remaining work includes:

1. Retain the resolved PostgreSQL image identity/digest and complete the runtime manifest requirements.
2. Implement executable general catalog and grants/RLS assertions against the approved baseline.
3. Implement and execute the three-table Critical RLS regression suite, preserving existing rows, constraints and service-role access. Its production application remains separately gated by external-consumer verification and explicit authorization.
4. Implement and execute the Coach–Athlete schema, acceptance, idempotency and transaction-atomicity suites against the approved CA-03/CA-04 physical contract.
5. Implement deterministic independent-session race tests for competing acceptance, mapping uniqueness, Customer state races, rollback atomicity and lock ordering.
6. Extend the database workflow to run every mandatory suite, fail on skipped suites, and retain redacted per-suite evidence.
7. Update the acceptance/evidence register with exact commits, runtime versions, suite identifiers and results; no suite may be marked Verified without an execution artifact.

### 16.4 Sequencing dependency requiring explicit resolution

The current contract describes CA-02 as a prerequisite to physical CA-03/CA-04 implementation, while ENV-05 and parts of ENV-06 require the CA-03/CA-04 schema and RPCs to exist before their integration and concurrency tests can execute. The Critical RLS suite likewise depends on the separately approved remediation target state.

A coherent staged interpretation is:

- **CA-02 foundation gate (now partly verified):** pinned local runtime, local-only safety, exact clean migration replay, deterministic catalog baseline and existing-schema Storage checks.
- **Implementation-linked verification:** author schema-specific tests with the separately authorized CA-03/CA-04 and Critical RLS changes; execute them against the resulting disposable database before those database changes can be accepted.
- **CA-02 final closure:** only after all mandatory suites in §11 pass and evidence is retained.

**Project Owner decision — approved 2026-12-25:** the three-gate sequencing model above is approved as the execution order for CA-02 and its dependencies. This resolves the sequencing ambiguity only; it does not change, weaken or waive any acceptance criterion in §11, and it does not mark CA-02 closed.

The gates are interpreted as follows:

1. **CA-02 Foundation gate:** establish the pinned disposable runtime, local-only safety, exact clean migration replay and deterministic catalog baseline, including the existing-schema Storage checks. The RTI-02 evidence satisfies the currently implemented portion; ENV-01 and ENV-04 remain partial where the work-package table says so.
2. **Implementation-linked verification:** after separately authorized CA-03/CA-04 and Critical RLS implementation changes exist, add and execute the schema-specific acceptance, security, transaction and concurrency suites against the disposable database. Test authoring may be prepared in advance where it does not assume unapproved physical schema decisions; execution requiring those objects is dependent on the corresponding implementation.
3. **CA-02 Final closure:** retain passing evidence for every mandatory §11 criterion and close CA-02 only when the full Definition of Done is satisfied.

This approval is a sequencing decision, not authorization to implement CA-03/CA-04, apply Critical RLS remediation, modify hosted Supabase, deploy, or waive any separate approval boundary. CA-02 remains OPEN until final closure evidence exists.

### 16.5 Authorization and non-interference boundary

The completed RTI-02 work implements the previously approved local/disposable harness scope only. It does not authorize or claim:
- hosted Supabase SQL, migration repair, migration push, remote ledger changes or production data access;
- application, Coach–Athlete schema/RPC, or Critical RLS remediation implementation;
- hosted project/branch creation, deployment or release;
- promotion of plumbing checks to Coach–Athlete concurrency evidence.

Any production or hosted operation requires a separate explicit decision naming the exact operation and target. The RTI-02 local runtime must remain disposable and synthetic-data-only.

## 16.6 Execution-ready work breakdown — preparation baseline — 2026-12-25

This breakdown converts the remaining gates into bounded work packages. It is a planning and traceability aid; it does not authorize implementation. "Ready to specify" means the expected assertions and evidence can be documented now. It does not mean that SQL, tests, workflows or application code may be created or executed.

### Gate 1 — CA-02 Foundation

| ID | Work package | Current status | Dependency | Deliverable | Acceptance / retained evidence |
|---|---|---|---|---|---|
| FND-01 | Complete runtime identity manifest | Partial; ENV-01 | Existing RTI-02 workflow and disposable stack | Retained manifest containing the resolved PostgreSQL image tag/digest, actual PostgreSQL server version, CLI pin/version, Docker runtime version and runner identity | Image identity is captured from the actual running stack, not inferred; manifest is attached to the workflow artifact and contains no credentials |
| FND-02 | General schema/catalog assertion suite | Not Run; ENV-04 | FND-01; approved seven-migration baseline and exception register | Executable assertions and reviewed expected catalog baseline | Tables/columns, constraints, indexes, functions, triggers, extensions and migration state match the approved baseline; unexpected objects or drift fail the suite; exact replay exception is represented explicitly |
| FND-03 | General grants/RLS/function-security suite | Not Run; ENV-04 | FND-02; approved role/policy baseline | Executable catalog assertions for table privileges, policies, RLS state and function owner/security/EXECUTE posture | Positive and negative role assertions pass; no unreviewed privilege, policy or RLS drift; SECURITY DEFINER functions have reviewed owner, fixed search_path and explicit grants |
| FND-04 | Foundation CI orchestration and evidence | Partial; ENV-07/08 | FND-01 through FND-03 | Workflow runs each Foundation suite and retains redacted per-suite results | A missing or skipped mandatory suite fails the job; failure diagnostics identify the suite; teardown runs on success and failure; no hosted credentials or remote target |

**Foundation gate exit rule:** FND-01 through FND-04 must have retained passing evidence for the scope they cover. Existing RTI-02 replay and Storage checks remain valid evidence, but do not substitute for FND-02/FND-03. The current Foundation gate is therefore **PARTIALLY VERIFIED**, not complete.

### Gate 2 — implementation-linked verification

This gate contains two independently governed workstreams. They share the disposable CA-02 runtime but do not authorize one another.

#### 2A. CA-03/CA-04 identity, invitation and mapping

| ID | Work package | Preparation that can be completed now | Implementation-linked acceptance / evidence |
|---|---|---|---|
| CA34-T01 | Physical schema and catalog test matrix | Map each approved physical object, FK, CHECK, unique/partial index and immutable field to the existing RTI package requirements | Catalog assertions prove Auth-link uniqueness, invitation independence from profile/mapping, mapping uniqueness/lifecycle, relationship uniqueness, block-history constraints and required composite FKs |
| CA34-T02 | Auth and Customer precondition matrix | Convert §7 and Customer concurrency contract into positive/negative scenarios; retain D-01 external hard-delete uncertainty and authoritative Customer archived-state source as explicit preconditions | Pinned local Auth behavior proves current verified email semantics; Customer lock/revalidation handles deleted, soft-deleted, archived, wrong-type and ownership-changed states without profile/mapping/relationship side effects |
| CA34-T03 | Invitation and block command matrix | Trace RPCs and outcomes in package §8 to INV/ID/SEC/IDEM acceptance identifiers | Create/list/inbox/resend/revoke/reject/block behaviors satisfy privacy, expiry, token, idempotency and block requirements; no raw token/hash or protected Customer/Coach identity leaks |
| CA34-T04 | Acceptance and transaction atomicity matrix | Trace PD-UX-04/06/07/08 and AC-INV/AC-TX requirements to deterministic fixtures and expected state deltas | Successful, rejected, expired, blocked and conflict outcomes match the contract; injected failure leaves no partial profile, mapping, relationship, invitation, receipt, audit or outbox writes |
| CA34-T05 | Independent-session concurrency matrix | Specify barriers, actors, session count, initial state and expected winner/invariants for each race in CA-02 §6.4 and RTI package §6 | Competing same-email acceptance, same-invitation retry, Auth-user profile race, mapping uniqueness, Customer state race, block/accept race and rollback/lock-order tests pass on separate DB sessions |
| CA34-T06 | CI and traceability integration | Define required suite names and evidence fields without creating executable tests/workflows | CI runs all mandatory suites, fails on skipped suites, and retains per-suite redacted evidence tied to exact commit and runtime manifest |

**Dependency boundary:** CA34-T01 through CA34-T06 may be specified as documentation now. Their executable tests and database execution require the separately authorized CA-03/CA-04 implementation artifacts. RTI-03 through RTI-09 remain the approved implementation sequence in `docs/coach-athlete-ca03-ca04-rti-implementation-package.md`; this document does not reorder or authorize those tasks. RTI-10 is the implementation-linked verification and handover package.

**Known stop conditions to preserve:** D-01 external/admin/other-client hard-delete and normalized Customer writer inventory is OPEN/UNKNOWN; the authoritative persisted Customer archived-state source must be identified and verified before implementing eligibility checks; Auth email-confirmation semantics must be proven on the pinned local runtime; Vault/pgcrypto encrypted delivery behavior must be validated before enabling durable token delivery. Do not resolve any of these by assumption.

#### 2B. Critical RLS remediation

| ID | Work package | Preparation that can be completed now | Implementation-linked acceptance / evidence |
|---|---|---|---|
| RLS-T01 | External-consumer inventory | Produce a bounded inventory checklist for deployed Edge Functions, SQL functions/jobs, scheduled jobs, BI/reporting, legacy app versions, third-party clients and other backends using `audit_events` or `idempotency_records` | Owner-reviewed evidence confirms consumers and access roles; unknown consumers remain a blocker to restricting access |
| RLS-T02 | Three-table target-state test matrix | Map SEC-RLS-01..04 and the remediation plan's §6 assertions to catalog, role and data-preservation cases | `custom_exercises`, `audit_events` and `idempotency_records` meet the approved RLS/grant matrix; existing rows, constraints, indexes, FKs and service-role access are preserved |
| RLS-T03 | Current application regression matrix | Specify regression coverage for the existing Flutter `coach_entities` custom-exercise path and dependent FKs | Existing behavior passes; no unrelated table, ACL, policy or RLS flag changes |
| RLS-T04 | CI/evidence and rollout review | Define evidence package: before/after catalog and row counts, full role matrix, migration replay, tests and Security Advisor result | All SEC-IMP-01..06 acceptance points are evidenced; production apply remains separately authorized |

**Dependency boundary:** RLS-T01 is a prerequisite to any restriction of `audit_events` or `idempotency_records`. The implementation and local verification of the target state require the separately approved remediation implementation and CA-02 runtime. Production deployment requires a separate explicit authorization. CA-03/CA-04 work does not close or waive this RLS workstream.

### Gate 3 — CA-02 Final closure

No separate shortcut or reduced DoD is introduced. Final closure is a roll-up of the complete §11 Definition of Done and the applicable workstreams above.

| Final check | Required evidence source | Closure rule |
|---|---|---|
| Runtime identity and local-only safety | FND-01; existing RTI-02 workflow/artifacts | Exact runtime identity retained; destructive target guard demonstrated |
| Exact migration replay and deterministic baseline | Existing RTI-02 evidence; FND-02 | Two clean replay results match the approved baseline and exception register |
| Catalog, grants and RLS | FND-02/FND-03; RLS-T02 where applicable | All mandatory assertions pass; no unreviewed drift |
| Coach–Athlete schema and acceptance | CA34-T01 through CA34-T04 | Physical contract and all required outcomes pass |
| Independent-session concurrency and atomicity | CA34-T05 | Every mandatory race has deterministic passing evidence |
| CI parity, skipped-suite failure and evidence retention | FND-04; CA34-T06; RLS-T04 where applicable | CI executes the required suites on the pinned disposable runtime and retains redacted per-suite artifacts |
| Release/security boundaries | RLS-T01/T04 and separate authorization records | External-consumer dependencies resolved; production operations remain blocked absent explicit authorization |

**CA-02 closure remains an evidence-based decision.** A work package can be marked Verified only with an execution artifact tied to the exact commit and runtime. A design document, passing Flutter CI, RTI-02 replay, advisory-lock plumbing, or a sequential test cannot be substituted for an unexecuted mandatory suite.

## 16.7 Preparation outputs and implementation boundary

The following documentation work is in scope before implementation starts:

- Maintain the test traceability matrices above and map each assertion to the existing normative CA-03/CA-04 and Critical RLS identifiers.
- Define deterministic synthetic fixture states, independent-session actors/barriers and expected database deltas.
- Define evidence naming/content requirements and the rule for classifying Not Run, Blocked, Failed and Verified.
- Record unresolved external dependencies and owner decisions as explicit stop gates.

The following remain out of scope until separately authorized:

- Creating or changing migrations, SQL functions, executable database tests, application code or CI workflows.
- Running Docker/Supabase CLI/database commands or executing SQL.
- Modifying hosted Supabase, remote migration history, production data, grants, policies or RLS.
- Creating hosted projects/branches, deploying or releasing.

The three-gate approval changes sequencing only. It does not convert the approved CA-03/CA-04 implementation package into an implementation authorization, and it does not authorize Critical RLS implementation.

## 16.8 Current gate status after decomposition

| Gate | Status | Remaining exit blockers |
|---|---|---|
| CA-02 Foundation | **PARTIALLY VERIFIED** | FND-01 complete runtime identity manifest; FND-02 general catalog suite; FND-03 general grants/RLS suite; FND-04 complete CI orchestration/evidence |
| CA-03/CA-04 implementation-linked verification | **SPECIFIED / EXECUTION BLOCKED BY IMPLEMENTATION** | Executable schema, Auth, acceptance, atomicity and concurrency suites require separately authorized implementation artifacts and resolution of listed stop conditions |
| Critical RLS implementation-linked verification | **SPECIFIED / EXECUTION BLOCKED BY PRECONDITIONS** | External-consumer inventory, target-state implementation, three-table regression suite and evidence; production apply separately gated |
| CA-02 Final closure | **OPEN** | Every §11 DoD criterion must be satisfied with retained evidence |

No application, migration, SQL test, workflow, hosted resource or database was changed or executed by this planning update.


## 16.9 Detailed verification traceability matrices — 2026-12-25

The scenario-level matrices are maintained in `docs/ca02-ca34-critical-rls-verification-matrices.md`. That document decomposes FND-01–FND-04, CA34-T01–T06 and RLS-T01–T04 into setup/action/expected-result/evidence assertions and maps them to the normative requirement IDs, RTI tasks and existing verification catalogue.

The matrix document is subordinate to this contract and the approved CA-03/CA-04 and Critical RLS source contracts. It does not create new product behavior or alter the Definition of Done. All newly specified cases are Designed / Not Run. Execution remains gated by the three-gate model, the listed stop conditions, and separate implementation authorization. Unknown Customer archived-state semantics, external Customer writers/deleters, Auth verification behavior, encrypted-delivery runtime behavior and external consumers of operational tables remain explicit blockers; no assumptions are introduced.

Evidence naming, minimum per-run metadata, independent-session barrier traces, rollback assertions, role/privilege probes and suite-skipping failure criteria are defined in the matrix document. CA-02 Final closure remains OPEN until all mandatory §11 criteria have passing evidence tied to the exact commit and runtime.


## 16.10 CA-02 Foundation source audit — 2026-12-25

A static audit of the current `main` workflow, RTI-02 scripts, CLI pin, Supabase config, catalog query and test runner is recorded in `docs/ca02-ca34-critical-rls-verification-matrices.md` §10.

The audit distinguishes existing RTI-02 evidence from the full Foundation exit criteria:
- FND-01 remains partial: CLI and PostgreSQL major are checked; Docker version is recorded; resolved PostgreSQL image digest and a unified runtime manifest are missing.
- FND-02 remains Not Run: two clean replay fingerprints prove repeatability, not correctness against a reviewed expected catalog baseline.
- FND-03 remains Not Run: catalog metadata and Storage-specific assertions exist, but the general grants/RLS/function-security role matrix and effective-role probes do not.
- FND-04 remains partial: the workflow runs the bounded harness and uploads evidence, but required suites can remain Not Run without failing the workflow; missing artifacts are configured as warnings.

The minimum remaining Foundation implementation sequence is FND-01 runtime identity evidence, FND-02 catalog assertions, FND-03 security assertions, FND-04 fail-closed suite orchestration, then one retained passing evidence run. These steps require changes to harness/test/workflow artifacts and are not performed by this documentation-only audit. CA-02 Foundation remains PARTIALLY VERIFIED; CA-02 Final closure remains OPEN.
