> **Current status — 2026-12-28:** This document was absent from `feat/ca03-ca04-rti03-rti10` and is copied from `docs/ca02-runtime-verification-status` at `ab28efe6302fdf435775fb01e640ec7da8349ec3`. Sections 1–10 retain that historical design. Section 11 is the current Critical RLS execution design and baseline. Current CA-03/CA-04 results are in `coach-athlete-ca03-ca04-verification-matrix.md`.

# CA-02 / CA-03 / CA-04 — Verification Traceability Matrices

**Status:** DESIGN COMPLETE / NOT EXECUTED  
**Scope:** Documentation-only test design for CA-02 Foundation, CA-03/CA-04 implementation-linked verification, and the separately gated Critical RLS remediation.  
**Normative sources:** `coach-athlete-ca02-disposable-runtime-verification-contract.md`, `coach-athlete-ca03-ca04-implementation-contract.md`, `coach-athlete-ca03-ca04-rti-implementation-package.md`, and `supabase-critical-rls-remediation-plan.md`.

This document makes the existing verification obligations traceable. It does not amend product behavior, physical schema, SQL, RPC signatures, security policy, or any previously approved acceptance criterion. Test identifiers below are planning identifiers unless explicitly identified as existing normative IDs. Every scenario is **Designed / Not Run** until an implementation artifact and retained evidence exist.

## 1. Gate and execution status

| Gate | Test group | Design status | Execution status | Entry condition |
|---|---|---|---|---|
| CA-02 Foundation | FND-01 runtime manifest | Specified | Partial evidence; completion pending | Disposable local runtime |
| CA-02 Foundation | FND-02 catalog/schema | Specified | Not Run | Exact migration replay and approved baseline |
| CA-02 Foundation | FND-03 grants/RLS/function security | Specified | Not Run, except existing RTI-02 Storage checks | Exact migration replay and approved baseline |
| CA-02 Foundation | FND-04 CI orchestration/evidence | Specified | Partial; current RTI-02 workflow is narrower | FND-01–03 test contracts |
| CA-03/04 linked | CA34-T01 schema/catalog | Specified | Blocked | CA-03/04 physical implementation on disposable DB |
| CA-03/04 linked | CA34-T02 Auth/Customer preconditions | Specified | Blocked | Physical implementation; runtime semantics and Customer source verified |
| CA-03/04 linked | CA34-T03 invitation/block commands | Specified | Blocked | RPC implementation and fixtures |
| CA-03/04 linked | CA34-T04 acceptance/atomicity | Specified | Blocked | Acceptance RPC and transaction support implementation |
| CA-03/04 linked | CA34-T05 concurrency | Specified | Blocked | Independent-session harness and implemented locking/constraints |
| CA-03/04 linked | CA34-T06 CI/evidence/traceability | Specified | Blocked | Mandatory suites implemented |
| Critical RLS | RLS-T01 external consumer inventory | Defined as prerequisite | Open / unknown | Confirmation from deployed external consumers and owners |
| Critical RLS | RLS-T02 target-state DB matrix | Specified | Not Run | RLS remediation implementation separately authorized |
| Critical RLS | RLS-T03 application regression | Specified | Not Run | Disposable target-state DB and current app baseline |
| Critical RLS | RLS-T04 CI/evidence/rollout | Specified | Not Run | RLS-T01–03 and separately authorized implementation |

CA-02 uses the approved three-gate sequencing: Foundation first; implementation-linked tests after separately authorized CA-03/04 and Critical RLS implementation; final CA-02 closure only after every mandatory §11 suite has passing retained evidence. This sequencing does not waive or reduce any Definition of Done.

## 2. Test execution conventions

- Execute database tests only against a fresh disposable local Supabase/PostgreSQL environment created by the approved harness. Never use hosted/production databases.
- Use deterministic synthetic UUIDs and synthetic records. Do not copy production data or use real personal data.
- Catalog assertions must compare against an explicit expected baseline and report unexpected additions, removals, or definition changes.
- Security tests must distinguish SQL permission errors, RLS violations, and successful statements affecting zero rows. A zero-row UPDATE/DELETE is not evidence that a forbidden mutation succeeded.
- Transactional tests must assert both committed state and absence of partial writes after rollback.
- Concurrency tests must use independent database sessions and deterministic barriers. Sequential tests, mocks, or a single transaction do not satisfy CA34-T05.
- Every run records exact commit SHA, CLI version, Docker/runtime version, PostgreSQL image tag and digest, server_version, runner identity, suite/test IDs, exit status, and redacted artifacts.
- Any test not executed or lacking retained evidence remains **Not Run**. No design document, workflow green check, or RTI-02 replay alone proves an unexecuted suite.

## 3. CA-02 Foundation matrix

### 3.1 FND-01 — runtime manifest

| Case | Setup / action | Expected assertion | Evidence |
|---|---|---|---|
| FND-01-01 | Start the disposable stack through the exact pinned CLI | CLI release and checksum match repository pin | CLI version/checksum log |
| FND-01-02 | Inspect running Docker engine/runtime | Exact engine version and runner identity captured; no claim of a Docker pin unless one is actually adopted | Runtime manifest |
| FND-01-03 | Inspect resolved PostgreSQL container image | Image repository, tag and immutable digest retained | Image inspection output |
| FND-01-04 | Query local PostgreSQL server | Actual server_version and major recorded; major is 17 | Redacted SQL/runtime output |
| FND-01-05 | Inspect target identity before destructive commands | Target is local/loopback; no hosted link or production credential is used | Local-target guard output |
| FND-01-06 | Inspect environment/configuration | No production secrets or credentials enter test process/logs | Redacted environment audit |

**Completion rule:** FND-01 is Pass only when all six records are retained for the same exact commit and runtime. Current CLI 3.7.0 / PostgreSQL 17 evidence is not by itself completion: Docker is not independently pinned and the resolved image digest is not yet retained as a distinct artifact.

### 3.2 FND-02 — catalog and migration baseline

| Case | Setup / action | Expected assertion | Evidence |
|---|---|---|---|
| FND-02-01 | Fresh empty disposable database; apply all approved tracked migrations | Every migration applies once; no skipped or manually repaired history | Migration log + ledger snapshot |
| FND-02-02 | Capture schema catalog | Tables, columns, types, nullability, defaults, constraints, indexes, functions, triggers and extensions match reviewed baseline | Catalog snapshot |
| FND-02-03 | Capture migration ledger | Ledger equals the explicitly approved tracked baseline and documented historical exceptions | Ledger comparison |
| FND-02-04 | Repeat from a second clean database | Second catalog fingerprint equals first; no unexplained diff | Two fingerprints + diff |
| FND-02-05 | Compare unexpected catalog objects | No unapproved object, definition or ownership drift | Machine-readable catalog diff |
| FND-02-06 | Inspect Storage metadata | RLS enabled, private `user-backups` bucket exactly once, four expected policies; retain existing RTI-02 evidence as a distinct sub-suite | Storage assertion report |

FND-02 does not reinterpret or repair remote migration history. The accepted `access_waitlist` historical exception remains a documented exception; no remote ledger mutation is part of this test design.

### 3.3 FND-03 — grants, RLS and function security

| Case | Setup / action | Expected assertion | Evidence |
|---|---|---|---|
| FND-03-01 | Enumerate table/schema privileges for API and trusted roles | Actual grants match the reviewed role matrix; no unexpected broad grants | Privilege matrix |
| FND-03-02 | Enumerate RLS flags and policies for all relevant application tables | RLS state and policy definitions match the reviewed baseline | RLS catalog report |
| FND-03-03 | Enumerate functions and effective EXECUTE privileges | Owner, SECURITY INVOKER/DEFINER, fixed search_path where required, and EXECUTE grants match approved contract | Function-security report |
| FND-03-04 | Probe representative anon/authenticated/trusted-role access | Positive and negative access outcomes match each table's approved contract | Role-probe report |
| FND-03-05 | Compare before/after catalog and privilege snapshots | No unrelated ACL, RLS, ownership or function-security changes | Catalog/ACL diff |

The general FND-03 suite is not replaced by the RTI-02 Storage-specific assertions. Critical RLS target-state assertions are separately tracked in §5 and require their own authorization and preconditions.

### 3.4 FND-04 — CI orchestration and retained evidence

| Case | Setup / action | Expected assertion | Evidence |
|---|---|---|---|
| FND-04-01 | Trigger database workflow on declared paths and manual dispatch | Workflow runs against exact checkout and disposable local stack | Workflow run metadata |
| FND-04-02 | Execute mandatory suite registry | Every mandatory suite is invoked; missing or skipped suite fails the job | Suite manifest + workflow log |
| FND-04-03 | Force a controlled test failure in disposable CI test setup | Workflow fails and still tears down stack | Failure/teardown log |
| FND-04-04 | Complete successful run | Per-suite result, runtime manifest, migration ledger and catalog diff are uploaded | Artifact inventory |
| FND-04-05 | Inspect retained artifacts | No JWT, password, service-role key, personal data or credential-bearing connection string | Redaction check |

The current RTI-02 workflow is valid evidence for its bounded replay/Storage scope, not proof that FND-02/FND-03 or the full CA-02 suite registry is implemented.

## 4. CA-03/CA-04 implementation-linked matrix

### 4.1 CA34-T01 — schema and catalog

| Case | Normative traceability | Setup / action | Expected assertion |
|---|---|---|---|
| CA34-T01-01 | RTI-03; ID-001–ID-010 | Inspect `athlete_profiles` identity constraints | Auth user link is NOT NULL, unique and RESTRICT-linked; no unlinked profile is introduced |
| CA34-T01-02 | RTI-03; ID-001–ID-010 | Inspect mapping keys and constraints | Stable Coach/Customer history identity; composite relationship target; one non-archived Coach/Athlete mapping |
| CA34-T01-03 | RTI-03; ID-035–ID-039 | Inspect block-history schema | Active Coach/Athlete block-pair uniqueness and protected history contract |
| CA34-T01-04 | RTI-04; ID-011–ID-018 | Inspect invitation schema and state CHECKs | Pending invitation has no AthleteProfile or mapping dependency; immutable Coach/Customer/recipient context; one Pending per Coach/Customer |
| CA34-T01-05 | RTI-05; IDEM-001–003 | Inspect audit/idempotency/outbox support schema | Dedicated support tables; minimal receipt; plaintext raw token absent from stored delivery data |
| CA34-T01-06 | RTI-08; INV-022/023 | Inspect relationship constraints | At most one Active relationship per Athlete; relationship-to-mapping integrity proves matching Coach/Athlete |
| CA34-T01-07 | RTI-06; SEC-001–009 | Inspect function ownership, grants and security configuration | Dedicated least-privilege RPC boundary; no direct client DML; helper functions not client-executable |
| CA34-T01-08 | RTI-03–09; full catalog baseline | Compare before/after schema | Only approved CA-03/04 objects and definitions are added; no unrelated object/policy drift |

Do not infer exact SQL object names where the normative package permits repository naming conventions. Assertions must target the approved keys and invariants, not an invented implementation spelling.

### 4.2 CA34-T02 — Auth and Customer preconditions

| Case | Normative traceability | Action | Expected assertion |
|---|---|---|---|
| CA34-T02-01 | Product invariant 5; Auth contract §7 | Compare mixed-case/whitespace email using the approved expression | Normalization is exactly `lower(trim(email))` / `lower(btrim(email))`; no provider alias folding |
| CA34-T02-02 | Product invariant 7; Auth contract §7 | Accept with unconfirmed Auth email | Acceptance denied; no profile lookup or domain writes |
| CA34-T02-03 | Product invariant 7; ID-026 | Change Auth email before acceptance | Old invitation mismatches; no profile lookup; revoke/resend required |
| CA34-T02-04 | Product invariant 6; ID-027 | Change Auth email after successful acceptance | Auth/Profile identity remains anchored to Auth UUID; no email relinking |
| CA34-T02-05 | Product invariants 8–9; PD-UX-06; ID-017/018/031 | Accept after Customer missing, deleted, archived, wrong type or ownership transfer | Same-email Pending group invalidated; no profile/mapping/relationship writes |
| CA34-T02-06 | Customer concurrency contract §5 | Race Customer delete/ownership transfer against acceptance | Outcome is serialized by authoritative Customer row lock; no cascade loss or partial state |
| CA34-T02-07 | RTI-01 stop condition; Customer contract | Resolve persisted authoritative `isArchived` source and hard-delete writers before implementation | Test input derives from verified source; unknown source or external writer inventory blocks execution rather than assuming false/no writer |
| CA34-T02-08 | Auth contract §7 | Verify actual pinned Supabase Auth columns and server-side current-email semantics | `email_confirmed_at` and current email behavior support the normative comparison; otherwise stop, no substitute semantics |

CA34-T02-07 is a precondition, not permission to change Customer persistence. The current evidence has not established the authoritative persisted `isArchived` representation or whether external/admin/other-client hard-delete writers exist.

### 4.3 CA34-T03 — invitation and block commands

| Case | Normative traceability | Action | Expected assertion |
|---|---|---|---|
| CA34-T03-01 | RTI-07; INV-001–021 | Coach creates invitation for currently owned Customer | Immutable Coach/Customer/recipient context; no profile or mapping created for unmapped recipient |
| CA34-T03-02 | RTI-07; INV-001–021 | Create duplicate Pending invitation for same Coach/Customer | Canonical existing Pending returned; recipient/token not silently overwritten |
| CA34-T03-03 | RTI-07; INV-001–021 | Replace recipient | Explicit revoke then create required; immutable recipient remains unchanged on existing invitation |
| CA34-T03-04 | RTI-07; INV-001–021 | Resend valid Pending invitation | Same token/expiry reused; delivery attempt enqueued; no raw token in ordinary response/storage |
| CA34-T03-05 | RTI-07; INV-001–021 | Revoke/reject Pending invitation | Correct terminal state; encrypted delivery token cleared; audit/outbox behavior follows contract |
| CA34-T03-06 | RTI-07; INV-001–021 | List Coach invitations and Athlete inbox | Actor-scoped projection; inbox requires current verified email; no Customer ID, Coach ID, recipient email or token leaked |
| CA34-T03-07 | RTI-07; ID-035 | Create invitation when exact mapping identifies blocked Athlete | Generic unavailable; no invitation or delivery outbox created; no block/profile disclosure |
| CA34-T03-08 | RTI-07; ID-038 | Attempt direct block-table access or probe another Coach's block | Denied; no block existence, Athlete identity or history disclosed |
| CA34-T03-09 | RTI-07; ID-039 | Athlete blocks Coach from verified Pending invitation with existing linked profile | Coach derived from immutable invitation; same-Coach/same-email Pending group invalidated; no relationship revoked |
| CA34-T03-10 | RTI-07; ID-039 | Repeat block command when no linked AthleteProfile exists | No profile or block row created; approved generic unavailable outcome; rejection remains available |
| CA34-T03-11 | RTI-07; INV-001–021 | Attempt direct client DML on protected identity/invitation/support tables | Denied by grants/RLS; all writes use authorized RPC boundary |

The INV-001–021 range is retained as a source traceability range because the source package does not provide their individual scenario definitions in the material used to author this matrix. Do not fabricate one-to-one scenario names for those IDs; retain the detailed INV catalogue as the authoritative source when implementation test cases are authored.

### 4.4 CA34-T04 — verified acceptance and transaction atomicity

| Case | Normative traceability | Action | Expected committed state |
|---|---|---|---|
| CA34-T04-01 | ID-016; PD-UX-01–05 | First-time verified recipient accepts valid invite | Exactly one Auth-linked profile, exact mapping, one Active relationship, winner Accepted; competitors invalidated atomically |
| CA34-T04-02 | ID-019 | Accept when exact archived mapping exists | Same mapping row reactivated; no duplicate mapping |
| CA34-T04-03 | ID-020 | Encounter Customer mapping to another Athlete | Fail closed; no reassignment or partial writes |
| CA34-T04-04 | ID-021 | Encounter active Coach/Athlete mapping to another Customer | Fail closed; uniqueness preserved |
| CA34-T04-05 | ID-022; INV-023; PD-UX-07 | Auth-linked Athlete already has Active relationship | Reject; same-email Pending group invalidated; existing profile/mapping/relationship unchanged |
| CA34-T04-06 | ID-017/018; INV-022; PD-UX-06 | Customer unavailable or no longer Coach-owned | Commit group invalidation and minimal receipt; no profile/mapping/relationship write |
| CA34-T04-07 | ID-026 | Auth email no longer matches invitation | Mismatch; no profile lookup or group disclosure |
| CA34-T04-08 | ID-028 | Retry same idempotency key and same canonical payload | Same logical result; no duplicate domain/audit/outbox records |
| CA34-T04-09 | ID-029 | Reuse idempotency key with changed payload | `idempotency_conflict`; no side effect |
| CA34-T04-10 | ID-030 | Accept expired invitation before cleanup | Expiry transition commits; no profile/mapping/relationship writes |
| CA34-T04-11 | ID-033; SEC-001–009 | Attempt direct client mutation of protected tables | Denied; no bypass of RPC authorization |
| CA34-T04-12 | ID-034 | Probe list/inbox/errors for unrelated account existence | Privacy-safe response; no Customer/profile/invitation enumeration |
| CA34-T04-13 | ID-036 | Accept invitation where resolved Auth-linked Athlete is blocked | Same-email Pending group invalidated with `coach_blocked`; no mapping/relationship write |
| CA34-T04-14 | IDEM-001–003; transaction contract | Inject failure after each intermediate write boundary | Entire command rolls back profile, mapping, relationship, invitation, audit, outbox and success receipt |
| CA34-T04-15 | ID-039 | Verify block command does not create missing AthleteProfile | No profile/block row; no side effect beyond approved result |
| CA34-T04-16 | RTI-08; PD-UX-08 | Verify block does not revoke existing relationship | Existing Active relationship remains unchanged; block prevents only new relationship |

For PD-UX-06/07/08 outcomes that intentionally invalidate invitations, the invalidation and minimal receipt are expected committed outcomes, not rollback cases. Conflict/unexpected DB errors must roll back all writes.

### 4.5 CA34-T05 — independent-session concurrency

Each case must coordinate two or more independent PostgreSQL sessions using barriers. Capture session identifiers, transaction start/commit order, lock/resource sequence, barrier release, result per session and final catalog/data invariants.

| Case | Normative traceability | Competing operations | Required invariant |
|---|---|---|---|
| CA34-T05-01 | ID-023 | Two Coaches accept different invitations for the same normalized email | At most one acceptance wins; same-email competitors invalidated atomically; no partial writes |
| CA34-T05-02 | ID-024 | Same Auth user accepts invitations using different email contexts | Auth-user lock serializes; at most one Active relationship for Athlete |
| CA34-T05-03 | ID-025 | Two invitation creates for same Coach/Customer | At most one Pending; immutable recipient is not overwritten |
| CA34-T05-04 | ID-031 | Customer hard-delete/ownership mutation races with acceptance | Row-lock ordering determines one serial outcome; no cascade loss or partial acceptance |
| CA34-T05-05 | ID-032 | Archive and reactivate same mapping concurrently | One canonical mapping row; no duplicate active mapping |
| CA34-T05-06 | ID-028 | Same invitation acceptance retried concurrently with same idempotency key/payload | One logical committed outcome and no duplicate domain/outbox records |
| CA34-T05-07 | ID-029 | Same idempotency key submitted concurrently with different payloads | One canonical claim; conflicting payload receives idempotency_conflict; no second side effect |
| CA34-T05-08 | ID-037 | Block commits before competing mapped invitation/acceptance | Pair lock serializes; later invitation/acceptance denied according to block contract |
| CA34-T05-09 | ID-037 | Acceptance commits before subsequent block | Existing relationship is not revoked; later block only prevents new relationship |
| CA34-T05-10 | ID-023/024; relationship constraints | Concurrent relationship inserts for same Athlete | Partial unique Active relationship invariant is final guard |
| CA34-T05-11 | ID-020/021/032; mapping constraints | Competing mapping creation/reactivation for same Coach/Athlete | Partial unique non-archived mapping invariant holds |
| CA34-T05-12 | ID-037; global lock order | Overlapping commands acquire multiple resource classes | No lock-order inversion/deadlock under the documented global order; any deadlock is a failing result requiring analysis |
| CA34-T05-13 | Transaction contract; IDEM-001–003 | One session fails after intermediate writes while another retries | Failed transaction leaves no partial writes; retry observes only committed canonical state |

A concurrency pass requires deterministic repeatability over the defined run count adopted by the implementation test design. That count is not specified in the product contract and must be documented as a test-harness parameter, not invented as a product requirement.

### 4.6 CA34-T06 — CI, evidence and traceability

| Case | Action | Expected assertion |
|---|---|---|
| CA34-T06-01 | Run full mandatory suite registry on exact implementation commit | All CA34-T01–T05 suites execute; skipped/missing suite fails |
| CA34-T06-02 | Run against exact pinned disposable runtime | Runtime manifest is attached and matches FND-01 |
| CA34-T06-03 | Inspect suite output | Every test ID reports Pass/Fail/Not Run; no silent skip |
| CA34-T06-04 | Inspect artifacts | Redacted logs, catalog diff, session/race traces, transaction assertions and test summary retained |
| CA34-T06-05 | Inspect traceability | Every normative requirement/scenario maps to one or more test IDs; every test ID maps back to a requirement or explicit technical invariant |
| CA34-T06-06 | Inspect final evidence | Exact commit SHA, runtime identity and workflow run are cross-referenced; no evidence is generalized from another commit |

## 5. Critical RLS implementation-linked matrix

### 5.1 RLS-T01 — external consumer inventory (precondition)

| Case | Investigation | Required evidence / exit rule |
|---|---|---|
| RLS-T01-01 | Search tracked repository, deployed Edge Functions, scheduled jobs and backend services for reads/writes to `audit_events` and `idempotency_records` | Consumer inventory names each consumer, identity/role and access path |
| RLS-T01-02 | Confirm external/admin/legacy/BI/third-party consumers with system owners | Explicit owner confirmation; repository search alone is insufficient |
| RLS-T01-03 | For each direct anon/authenticated consumer, define and approve trusted server-side replacement | No operational-table privilege restriction until migration path is accepted |
| RLS-T01-04 | Record unknown/unreachable consumers | Unknown remains OPEN and blocks SEC-RLS-02/03 implementation |

No consumer inventory result is assumed by this document. The current repository search finding of no call sites is not proof that deployed external consumers do not exist.

### 5.2 RLS-T02 — three-table target-state catalog and role matrix

| Case | Normative traceability | Actor / operation | Expected assertion |
|---|---|---|---|
| RLS-T02-01 | SEC-RLS-01; SEC-F-01/02 | Catalog: `custom_exercises` | RLS enabled; intended authenticated owner policy only; no anon policy |
| RLS-T02-02 | SEC-RLS-01; SEC-F-01 | anon | SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER denied |
| RLS-T02-03 | SEC-RLS-01; SEC-F-02 | Auth user A | Own-row SELECT/INSERT/UPDATE/DELETE allowed |
| RLS-T02-04 | SEC-RLS-01; SEC-F-02 | Auth user A reading user B row | B row not visible |
| RLS-T02-05 | SEC-RLS-01; SEC-F-03 | Auth user A inserts row with B UID | RLS violation |
| RLS-T02-06 | SEC-RLS-01; SEC-F-04 | Auth user A changes owned row owner to B UID | RLS violation |
| RLS-T02-07 | SEC-RLS-01; SEC-F-02 | Auth user A updates/deletes B row | No row affected; not classified as successful mutation |
| RLS-T02-08 | SEC-RLS-02; SEC-F-05 | Catalog and anon/authenticated | RLS enabled; no client policies; no table privileges |
| RLS-T02-09 | SEC-RLS-03; SEC-F-05 | Catalog and anon/authenticated | RLS enabled; no client policies; no table privileges |
| RLS-T02-10 | SEC-RLS-01–03; SEC-F-06 | service_role | Required server-side operations remain allowed |
| RLS-T02-11 | SEC-RLS-01–03; SEC-F-07 | Before/after fixtures | Existing rows, PK/FK/index definitions and ownership preserved |
| RLS-T02-12 | SEC-RLS-04; SEC-F-08 | Full catalog/ACL comparison | No unrelated RLS, grants, ownership, schema or settings changes |
| RLS-T02-13 | SEC-F-10 | Repository/client secret scan | No service-role credential shipped to client |

### 5.3 RLS-T03 — current application regression

| Case | Action | Expected assertion |
|---|---|---|
| RLS-T03-01 | Run existing Flutter custom-exercise repository tests | Current app path remains on `coach_entities` |
| RLS-T03-02 | Exercise authenticated Coach entity read/upsert/soft-delete behavior | Existing owner-scoped behavior unchanged |
| RLS-T03-03 | Verify dependent `customer_exercise_records.custom_exercise_id` FK | FK and existing fixture references remain valid |
| RLS-T03-04 | Verify `customer_exercise_records` owner RLS | Existing policy behavior unchanged |
| RLS-T03-05 | Verify no new client path to legacy `custom_exercises` | Application continues to use `coach_entities`; no unrelated redirect |

### 5.4 RLS-T04 — CI and rollout evidence

| Case | Action | Expected assertion |
|---|---|---|
| RLS-T04-01 | Run migration + RLS suites on disposable local runtime | All target-state assertions pass before any deployment consideration |
| RLS-T04-02 | Compare full before/after catalog, ACL and row counts | Only three target tables change; data and structural objects preserved |
| RLS-T04-03 | Inspect CI artifacts | Redacted catalog, privilege, role-probe, regression and test reports retained |
| RLS-T04-04 | Inspect Security Advisor after separately authorized deployment | Three targeted Critical findings absent; this is deployment evidence, not a local test substitute |
| RLS-T04-05 | Verify deployment approval boundary | No production SQL/migration apply without explicit separate authorization |

## 6. Cross-suite requirement traceability

| Normative source / requirement | Mandatory test group(s) |
|---|---|
| CA-02 §11 Definition of Done | FND-01–FND-04; CA34-T06; all mandatory implementation-linked suites |
| CA-03/04 physical identity and mapping constraints; RTI-03 | CA34-T01; CA34-T04; CA34-T05 |
| Invitation schema/state contract; RTI-04 | CA34-T01; CA34-T03; CA34-T04 |
| Audit/idempotency/outbox contract; RTI-05 | CA34-T01; CA34-T04; CA34-T05 |
| RPC authorization/function security; RTI-06 / SEC-001–009 | CA34-T01; CA34-T03; CA34-T04; FND-03 |
| Invitation and block commands; RTI-07 / INV-001–021 | CA34-T03; CA34-T05 |
| Acceptance/block enforcement; RTI-08 / ID-016–039 / INV-022–023 | CA34-T02; CA34-T04; CA34-T05 |
| Mapping lifecycle; RTI-09 | CA34-T01; CA34-T04; CA34-T05 |
| End-to-end evidence; RTI-10 | CA34-T06 |
| Critical RLS SEC-RLS-01–04 / SEC-F-01–10 | RLS-T01–RLS-T04 |
| Critical RLS implementation SEC-IMP-01–06 | RLS-T01–RLS-T04, with SEC-IMP-01 aligned to FND-01/FND-02 |

## 7. Open inputs and explicit stop conditions

| Input / decision | Current status | Blocks |
|---|---|---|
| Resolved PostgreSQL image tag/digest and complete runtime manifest | Evidence incomplete | FND-01 completion |
| General catalog assertions and reviewed expected catalog baseline | Not run / baseline package required | FND-02 |
| General grants/RLS/function-security suite | Not run | FND-03 |
| Full CA-02 workflow orchestration and skipped-suite failure | Partial | FND-04 |
| Authoritative persisted Customer archived-state source (`isArchived`) | Not verified | CA34-T02 Customer eligibility cases and implementation |
| External/admin/other-client Customer hard-delete and normalized Customer writer inventory | OPEN / UNKNOWN | CA34-T02 race implementation readiness |
| Current verified Auth email semantics on pinned local runtime | Not verified | Acceptance enablement / CA34-T02 |
| Vault/pgcrypto encrypted delivery behavior | Runtime validation pending | RTI-05 / CA34-T01, CA34-T03 |
| External consumers of `audit_events` and `idempotency_records` | OPEN / UNKNOWN | RLS-T01 and SEC-RLS-02/03 |
| Critical RLS remediation implementation authorization | Not granted by this document work | RLS-T02 execution |
| CA-03/CA-04 physical implementation authorization | Not granted by this document work | CA34-T01–T06 execution |

Where an input is unknown, tests must not encode a guessed value or substitute behavior. Record the unresolved dependency and keep the affected test blocked.

## 8. Evidence naming and minimum record

Recommended artifact layout (names are proposed, not existing files):

```text
ca02/
  runtime-manifest.json
  migration-ledger.json
  catalog/
    replay-1.json
    replay-2.json
    diff.json
  foundation/
    fnd-02-catalog-tests.xml
    fnd-03-security-tests.xml
  ca34/
    schema-tests.xml
    auth-customer-tests.xml
    invitation-block-tests.xml
    acceptance-atomicity-tests.xml
    concurrency/
      sessions.json
      barriers.json
      outcomes.json
      final-state.json
  critical-rls/
    external-consumer-inventory.md
    catalog-acl-tests.xml
    role-matrix-tests.xml
    app-regression-tests.xml
  summary.json
```

Every suite record must include: suite ID, test ID, status, exact commit SHA, runtime manifest reference, workflow run URL/ID, start/end timestamps, exit status, assertion summary, artifact paths, and redaction result. Store no raw tokens, credentials, personal data or full credential-bearing connection strings.

## 9. Readiness decision

- **CA-02 Foundation:** PARTIALLY VERIFIED. FND-01 evidence hardening and FND-02/FND-03/FND-04 completion remain outstanding.
- **CA-03/CA-04 implementation-linked verification:** SPECIFIED / BLOCKED pending separately authorized implementation and mandatory precondition resolution.
- **Critical RLS:** SPECIFIED / BLOCKED pending external consumer inventory and separately authorized remediation.
- **CA-02 Final closure:** OPEN. No test design in this document is execution evidence.

This document is a test-design artifact only. It creates no SQL, migration, test code, workflow, application change, hosted operation, deployment or production authorization.


## 10. Repository source audit of CA-02 Foundation — 2026-12-25

This section records a static inspection of the current `main` implementation, not a new runtime execution. Inspected files and blob identities:

| File | Main blob SHA | Finding |
|---|---|---|
| `.github/workflows/rti-02-database-harness.yml` | `fec376b223d2e39585658a6ea1d95a87de10755e` | Fresh `ubuntu-latest`; exact checkout; Docker server version recorded; installs unpinned PostgreSQL client package; invokes RTI-02 harness; uploads artifacts for 14 days with missing artifacts set to warn; teardown always attempted |
| `tool/rti-02/cli-pin.env` | `db20502ebdec69b4e091faac1bb1094b135e53e0` | Supabase CLI 3.7.0 and per-platform SHA-256 pins; PostgreSQL major 17 |
| `supabase/config.toml` | `583466a07cf12dcc374f597582d374d1a00f83d5` | PostgreSQL major 17; seed disabled |
| `scripts/rti-02/run-harness.sh` | `0cbca3275c9f1621a94996d115195873a3613b74` | Exact tracked replay, local-target guard, Storage assertions, two clean catalog fingerprints, fixtures, independent-session plumbing, suite runner and teardown |
| `scripts/rti-02/capture-catalog.sh` | `6ad20d8946ca7acd541bd20a314027f3c5613a8c` | Captures a deterministic catalog/ledger text snapshot and hashes it; does not compare the snapshot to a reviewed expected catalog baseline |
| `supabase/harness/rti-02-catalog.sql` | `fd2b53fa541ad85916811181c06cd14432f9b949` | Captures extensions, schemas, relations/RLS flags, columns, constraints, indexes, policies, table grants, function owner/security mode/volatility, triggers, buckets and migration ledger |
| `scripts/rti-02/run-suites.sh` | `43bb830142b133f2348a97c9c5d93a982bff446d` | Explicitly reports catalog, grants/RLS, Coach–Athlete, concurrency and Critical RLS suites as Not Run; pgTAP is conditional on discovered SQL files |
| `scripts/rti-02/independent-sessions.sh` | `9d971b3277a04e043cbcca2e33ec41046c7acb81` | Proves two independent sessions observe advisory-lock contention; not a product-level race test |
| `supabase/tests/coach_entities_rls.sql` | `daa54f62ebef4db60078bef95c9a288502506a6b` | Commented manual recipe, not executable assertions |

### 10.1 FND-01 — actual evidence and remaining gap

**Already present in source/evidence generation:**
- Git commit SHA and runner OS/architecture.
- Docker server version string (not a Docker pin).
- Supabase CLI 3.7.0 release asset checksum and runtime version check.
- PostgreSQL major 17 configured and checked by the live local-target guard; actual server version is written to `local-target-guard.txt`.
- Loopback host, database name, PostgreSQL version and local Docker published port are checked before database commands.
- Local-target guard rejects hosted credentials, hosted URL, linked checkout and remote flags.

**Still missing for FND-01 Pass:**
1. Resolved PostgreSQL image repository, tag and immutable digest retained for the exact run.
2. One complete machine-readable manifest joining commit, runner, Docker engine, Supabase CLI/checksum, PostgreSQL image identity, server_version, architecture and run identity.
3. PostgreSQL client package version and any other runtime dependency versions needed to reproduce the run.
4. Evidence that the image identity is the one actually used by the local database container, not merely a configured tag.

Docker pinning itself is not currently a normative requirement. Do not silently convert “record Docker version” into “pin Docker”; any decision to pin it is separate. FND-01 remains **PARTIAL**.

### 10.2 FND-02 — catalog baseline: snapshot vs assertion

**Already present:** the catalog SQL records a meaningful subset of schema/security metadata and the harness compares two clean replay snapshots for byte-identical fingerprints. The migration inventory checks exactly seven tracked migration files and their expected names.

**Not yet demonstrated:** comparison against a reviewed, version-controlled expected catalog baseline; explicit assertions for required/forbidden objects and definitions; an explained allowlist for platform/runtime-generated objects; and complete coverage of the catalog dimensions required by the approved CA-02 §11 contract.

The current fingerprint proves repeatability between two executions of the same capture query. It does not prove that the resulting catalog is correct. The catalog query does not currently capture every relevant dimension, including role memberships, schema privileges/default privileges, function EXECUTE ACLs, sequence properties/privileges, and complete function configuration/search_path. These omissions must be reconciled against §11 before the suite can be called complete.

FND-02 remains **NOT RUN / ASSERTION BASELINE MISSING**. Do not label the current fingerprint as a passing catalog assertion suite.

### 10.3 FND-03 — grants/RLS/function security

**Already present:** the catalog snapshot includes table grants, RLS flags, policy definitions and function owner/SECURITY DEFINER/volatility metadata. RTI-02 separately verifies Storage RLS, private bucket and four Storage policies.

**Not yet demonstrated:** a reviewed expected role/privilege matrix; schema and function EXECUTE ACL assertions; default privileges and role-membership assertions; effective-role positive/negative access probes; and function search_path/security-definer safety assertions against the complete approved scope.

The suite runner explicitly records `rls_grants_suite=Not Run`. The commented `coach_entities_rls.sql` file is a manual recipe, not executable coverage. Storage-specific checks do not replace general grants/RLS/function-security verification.

FND-03 remains **NOT RUN**.

### 10.4 FND-04 — workflow orchestration

**Already present:** workflow triggers for relevant migration/harness changes and manual dispatch; exact checkout; bounded disposable runtime; evidence upload under `if: always()`; teardown under `if: always()`; suite runner records current Not Run statuses.

**Not yet demonstrated:** a mandatory suite registry that enumerates every required suite; fail-closed behavior when a required suite is missing, skipped or reports Not Run; per-suite machine-readable results and evidence; artifact presence as a required success condition; and a controlled failure-path test proving teardown and evidence retention.

The artifact upload currently uses `if-no-files-found: warn`, so missing evidence does not itself fail the workflow. The suite runner explicitly reports multiple mandatory groups as Not Run without failing the harness for those statuses. The current workflow therefore passes the bounded RTI-02 task, not the full CA-02 Foundation gate.

FND-04 remains **PARTIAL**.

### 10.5 Minimal Foundation completion sequence

| Order | Work item | Required result | Classification |
|---|---|---|---|
| 1 | FND-01 runtime identity evidence | Retain resolved PostgreSQL image digest and complete manifest | Harness/workflow change + new CI evidence |
| 2 | FND-02 catalog assertion contract | Reviewed expected catalog baseline, explicit assertions, platform-object allowlist and coverage reconciliation | Test design followed by executable test implementation |
| 3 | FND-03 security assertion contract | Expected grants/RLS/function-security matrix and role probes | Test design followed by executable test implementation |
| 4 | FND-04 suite orchestration | Mandatory suite registry, skipped/Not Run failure, per-suite artifacts and failure-path validation | Workflow/harness change |
| 5 | Foundation evidence run | All FND-01–04 pass on one exact commit/runtime; retain artifacts | CI execution |

The work above is the bounded remaining CA-02 Foundation implementation scope. Steps 1–4 change harness/test/workflow behavior and are therefore **not performed by this documentation-only update**. They require explicit authorization to modify those artifacts. No claim is made that documentation can close them.

### 10.6 Foundation exit decision

| Work package | Source-audit status | Gate status |
|---|---|---|
| FND-01 | Partial evidence; image digest and unified manifest absent | PARTIAL |
| FND-02 | Fingerprint only; expected catalog assertions absent | NOT RUN |
| FND-03 | Metadata capture and Storage-specific assertions only; general suite absent | NOT RUN |
| FND-04 | Current workflow runs bounded harness; Not Run suites do not fail workflow | PARTIAL |
| CA-02 Foundation | Exit criteria not satisfied | **OPEN / PARTIALLY VERIFIED** |

This audit does not execute Docker, Supabase CLI, SQL, database tests or GitHub Actions. It does not alter the approved CA-02 Definition of Done or authorize CA-03/CA-04, Critical RLS, hosted or production work.

## 11. Critical RLS baseline and completed test design — 2026-12-28

**Critical RLS status: Blocked.** No policy, grant or table was changed. The target state is specified in `supabase-critical-rls-remediation-plan.md` §§3–4, but that document does not authorize implementation. This workstream authorizes discovery, test design, baseline and evidence only.

### 11.1 Inventory

| Table | Historical hosted state (2026-12-18, documented) | Disposable runtime | Documented target state |
|---|---|---|---|
| `public.custom_exercises` | Owned by `postgres`; RLS disabled; no policies; `anon` and `authenticated` had SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN; `service_role` full privileges; 60 rows | Absent | RLS enabled; `anon` none; `authenticated` CRUD only; one policy `custom_exercises_owner_access` for `authenticated`, ALL, using and checking `(select auth.uid()) = user_id` |
| `public.audit_events` | Same owner, RLS and grants; 0 rows | Absent | RLS enabled; no client policies; `anon` and `authenticated` none; `service_role` preserved |
| `public.idempotency_records` | Same owner, RLS and grants; 0 rows | Absent | Same as `audit_events`; preserve unique `(user_id, client_key, scope)` index |

- Dependencies: `custom_exercises.parent_id` references itself; `customer_exercise_records.custom_exercise_id` references `custom_exercises.id`. Both are `ON DELETE RESTRICT`. `customer_exercise_records` is also absent from the disposable runtime.
- Application: Flutter custom exercises use `lib/core/remote/coach_entities_remote.dart` and `public.coach_entities`.
- External consumers: unknown. The historical hosted inventory listed seven Edge Functions (billing, waitlist, promo codes). It did not establish whether deployed functions, jobs, BI, legacy clients or third-party backends use these tables.
- The separate Coach–Athlete tables `coach_athlete_audit_events` and `operation_idempotency` are not substitutes for these tables.

### 11.2 Executable baseline

`scripts/rti-02/critical-rls-baseline.py` runs after the GoTrue suite. It reads the catalog and tracked repository and writes `rls-t01.json` through `rls-t04.json` with matching logs. Each suite records **Blocked** while its prerequisite is missing. If the three tables exist, RLS-T02 checks their catalog against the documented target and records **Fail** on a mismatch; a matching catalog still remains Blocked until two-user behavioral tests are executed.

### 11.3 Execution design

Common preconditions: pinned disposable local runtime (PostgreSQL 17.12, image 17.12.0.009, CLI 3.7.0), exact replay, synthetic data only. Target-state cases additionally require separate authorization to reproduce the legacy tables and apply the remediation locally. The full column definitions of the legacy tables are not in tracked migrations, so a faithful fixture schema must be supplied by the owner.

| ID | Preconditions | Role / session | Operation | Fixture | Expected result | Negative behavior | Cleanup | Evidence |
|---|---|---|---|---|---|---|---|---|
| RLS-T01 | Tracked checkout; local catalog readable | Read-only database observer; later, system owners | Search repository and local database functions; collect owner confirmations for deployed consumers | None | Every consumer is named with its role and access path; operational-table consumers use a trusted server path | Any unknown consumer, or any direct `anon`/`authenticated` consumer without an approved replacement, keeps the suite Blocked | None; read-only | `rls-t01.json`, `rls-t01.log`; separate signed owner confirmation |
| RLS-T02 | Authorized disposable reproduction of the three tables and dependent FK; documented target state applied | `postgres` observer; `anon`; authenticated A and B with separate JWTs; `service_role` | Inspect catalog; run the role matrix in §11.4 | Users A and B; one `custom_exercises` row each; one parent/child pair; one dependent `customer_exercise_records` row; one `audit_events` and one `idempotency_records` row per user | Target catalog and every positive and negative outcome in §11.4 | Permission denied must be SQLSTATE 42501; cross-user reads return no rows; cross-user UPDATE/DELETE affect zero rows and leave the row unchanged | Roll back each role-probe transaction; delete dependent rows before children and parents; delete synthetic users | `rls-t02.json`, `rls-t02.log`; before/after catalog, counts and FK snapshots |
| RLS-T03 | RLS-T02 target state available for the final regression; current app baseline can run earlier | Authenticated Coach A; unrelated Coach B | Run Flutter custom-exercise tests; read, upsert and soft-delete a `customExercise` in `coach_entities`; check dependent FK and its owner RLS | Synthetic `coach_entities` custom exercise for A | A reads, writes and soft-deletes its entity; app continues to use `coach_entities`; FK remains valid | B cannot read or change A's entity; no Flutter call to the three legacy tables | Delete synthetic entities and users | `rls-t03.json`, `rls-t03.log`; Flutter test log |
| RLS-T04 | RLS-T01–T03 evidence from the same commit | CI runner; Project Owner for approval | Evaluate registry; compare before/after catalogs; inspect redaction | Registry input and artifacts | All three preceding suites Pass; only the three target tables changed; artifacts redacted | Missing, skipped, failed or blocked suite keeps overall result Blocked; no deployment without separate approval | Harness teardown removes the disposable stack | `rls-t04.json`, `rls-t04.log`, `suite-results.json`; Security Advisor only after a separately authorized deployment |

### 11.4 RLS-T02 role matrix

| Role | Operation | Expected |
|---|---|---|
| `anon` | SELECT, INSERT, UPDATE, DELETE, TRUNCATE on each of the three tables | Permission denied |
| authenticated A | SELECT, INSERT, UPDATE, DELETE own `custom_exercises` | Allowed |
| authenticated A | SELECT B's `custom_exercises` | No row visible |
| authenticated A | INSERT `custom_exercises` with B's `user_id` | RLS violation |
| authenticated A | UPDATE own row's `user_id` to B | RLS violation |
| authenticated A | UPDATE or DELETE B's `custom_exercises` | Zero rows affected; B's row unchanged |
| authenticated A or B | SELECT, INSERT, UPDATE, DELETE `audit_events` or `idempotency_records` | Permission denied |
| authenticated A | TRUNCATE any of the three tables; check REFERENCES, TRIGGER, MAINTAIN | Denied |
| `service_role` | Required CRUD on each table | Allowed |
| `postgres` | Delete a parent exercise or an exercise referenced by `customer_exercise_records` | Foreign-key restriction |

### 11.5 Blockers

1. External consumer inventory is unconfirmed. Owners of deployed backends must confirm consumers before restricting `audit_events` and `idempotency_records`.
2. The three tables and `customer_exercise_records` are absent from tracked migrations and the disposable database. Their complete schema is not recorded in the repository.
3. Reproducing those tables and applying the remediation requires separate authorization.
4. Two-user behavioral tests, application regression on the target state, and post-deployment Security Advisor checks have not run.
