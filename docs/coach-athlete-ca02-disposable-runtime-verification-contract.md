# CA-02 — Pinned Disposable Supabase Runtime and Database Verification Contract

**Status:** TEST/ENVIRONMENT DESIGN COMPLETE — RUNTIME NOT CREATED OR EXECUTED  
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

The exact CLI version is deliberately **not guessed in this preparation document**. During implementation:

1. Select a stable CLI release compatible with the repository's Supabase config and PostgreSQL 17 local stack.
2. Verify its release notes and `supabase --help`, `supabase start --help`, `supabase db reset --help`, `supabase migration list --help` and `supabase test db --help`.
3. Pin the exact version in one repository-controlled mechanism and commit its lockfile or binary checksum.
4. Use the same exact version locally and in CI.
5. Record the CLI version, Docker version, PostgreSQL image tag/digest and PostgreSQL server version in every verification run.

Do not use a floating `latest` tag, unpinned `npx` invocation or implicit global CLI installation in CI.

### 2.3 Runtime prerequisites

- Docker Engine/Desktop version supported by the selected Supabase CLI.
- A disposable local Supabase stack isolated from the linked production project.
- No production service-role key, database password or production Auth credentials in local test configuration.
- Synthetic Auth users and synthetic fixtures only.
- Test teardown must stop and remove the disposable stack/volumes after evidence collection; retained artifacts must exclude secrets and personal data.

## 3. Repository configuration contract

The current `supabase/config.toml` contains the project ref and Auth/API/Edge Function settings, but no explicit `[db]` version declaration, seed configuration or CLI pin.

Implementation must:

- Preserve the existing project ref and deployed function JWT semantics.
- Add only configuration required for deterministic local PostgreSQL 17 operation.
- Define seed behavior explicitly; do not seed real or copied production rows.
- Avoid changing production Auth redirect URLs, Storage settings or Edge Function deployment configuration as a side effect of local test setup.
- Keep local-only values out of production deployment workflows.
- Document how a developer proves the CLI is operating against the local stack and not the linked remote project.

A local environment guard must fail closed if the target database host is not loopback/local or if a production project ref/credential is detected in a destructive test command.

## 4. Migration replay contract

The clean replay is blocked until CA-01 migration ledger/provenance decisions are resolved sufficiently to establish an authoritative tracked migration set.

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
