# Coach–Athlete — SQL Draft Cross-Review Findings

**Status:** Preparation review; findings are not implementation instructions or approval to execute SQL.  
**Reviewed refs:** `feature/coach-athlete-schema-draft` current branch versions of `docs/sql/coach-athlete-schema-review.sql`, `docs/sql/coach-athlete-security-rpc-review.md`, and P2/P3 design documents.  
**Scope:** Static document cross-review only. No SQL parser, PostgreSQL instance, Supabase project, migration replay, RLS test, or concurrency test was run.

## 1. Executive result

The SQL file is a partial relational foundation, not a complete MVP schema. It defines 15 tables covering identity/mapping, invitations/relationships/blocks, publications/media, executions/revisions, notifications, audit, idempotency, and outbox. The broader P2/P3 product design also requires profile attributes/preferences, goals/proposals, measurements/revisions/voiding, calendar and personal schedule, statistics/derived data, export/deletion workflows, feature activation/migration control, and operational deletion/restore controls. Those domains are not represented as concrete relational tables in the current SQL draft.

**Disposition: keep the SQL as a review draft. Do not treat it as migration-ready.** This review does not resolve DB-01–DB-26; it identifies additional cross-document completeness checks and precise next design tasks.

## 2. Concrete schema coverage observed

| Domain | Present in SQL draft | Cross-review result |
|---|---|---|
| Athlete identity | `athlete_profiles` | Identity shell only; profile attributes/preferences contract remains absent |
| Customer mapping | `coach_customer_athlete_mappings` | Present; lifecycle/cardinality findings DB-01/02 remain open |
| Invitations | `coach_athlete_invitations` | Present; normalization, timestamp combinations and transitions need DB-21/23 closure |
| Relationships and blocks | `coach_athlete_relationships`, `athlete_coach_blocks` | Present; identity lifecycle and revocation access matrix need closure |
| Publications and media | `workout_publications`, `workout_publication_media` | Present; immutable-column enforcement and source/asset contract remain open |
| Execution | `workout_executions`, `workout_execution_exercises`, `workout_execution_sets`, `workout_execution_revisions` | Present; child invariants, target integrity and frozen uniqueness remain open |
| Notifications and operations | `user_notifications`, `notification_outbox`, `coach_athlete_audit_events`, `operation_idempotency` | Foundation present; event routing, replay authorization, retry/dead-letter and audit privacy need closure |
| Goals/proposals | — | Missing concrete schema proposal |
| Measurements/revisions | — | Missing concrete schema proposal |
| Calendar/personal schedule | — | Missing concrete schema proposal |
| Export/deletion | — | Missing job/request schema and deletion propagation ledger |
| Preferences | — | Missing ownership, field catalogue and persistence decision |
| Statistics | — | Correctly intended as derived data, but source contract, query windows and rebuild/invalidation contract need definition |
| Feature flags/migration control | — | No concrete server-side activation or migration-state contract in SQL draft |

## 3. Findings requiring design closure

### SQLX-01 — MVP domain schema is incomplete
**Evidence:** The SQL draft creates 15 tables; none represents goals/proposals, measurements/revisions, export jobs, deletion requests, calendar entries/personal schedule, or user preferences. P2 DB-13–DB-20 and P3 §12 describe these domains but do not by themselves define executable field-level schema.

**Required preparation:** For each domain, define entity ownership, relationship scope, primary/foreign keys, status lifecycle, timestamps, immutable/history rules, privacy classification, indexes, RLS policy intent, command/query surface, and test IDs. Do not add tables solely to mirror UI screens; identify canonical aggregates first.

### SQLX-02 — Profile identity shell is not a profile contract
**Evidence:** `athlete_profiles` contains identity linkage and timestamps only. R-76–R-78 and R-141–R-150 distinguish AthleteProfile, CoachProfile, account identity and preferences.

**Required preparation:** Define the minimum AthleteProfile fields actually required by approved MVP, field-level edit authority, visibility to an active Coach, validation, nullable/unknown semantics, and which preferences are account-scoped versus capability-scoped. Preserve the rule that profile edits do not mutate Customer records or snapshots.

### SQLX-03 — Measurement correction semantics need a canonical effective-value model
**Evidence:** P2 DB-15 requires append-only corrections and logical voiding; R-133–R-140 require provenance, units, author and deterministic trends. The current SQL draft has no measurement tables.

**Required preparation:** Define measurement event identity, supported/custom type registry, value representation/precision, unit compatibility, measured versus recorded timestamps, author/provenance, correction sequence, void reason/actor/time, and deterministic effective-value query. Clarify whether correction revisions are generic or domain-specific; do not silently reuse execution revision tables.

### SQLX-04 — Goals and proposal history need explicit state contracts
**Evidence:** R-128–R-132 and P2 DB-14 require relationship-owned goals, Athlete proposals, Coach decisions, immutable Achieved state and preserved history. No corresponding tables or RPC rows exist in the SQL draft.

**Required preparation:** Define goal status transition graph, field mutability by state, proposal snapshot/diff representation, accept/reject semantics, idempotency and concurrent decision handling. Ensure proposals cannot mutate an agreed goal before Coach acceptance.

### SQLX-05 — Calendar data must separate three concepts
**Evidence:** R-118–R-127 distinguish program structure, Coach-published schedule snapshot, and Athlete personal schedule. P2 DB-18 identifies this distinction. No schedule persistence contract appears in SQL draft.

**Required preparation:** Specify date-only versus zoned timestamp types, schedule snapshot version binding, personal schedule ownership/privacy, uniqueness for session occurrence keys, rescheduling behavior, and the invariant that planned/overdue dates never create execution or automatic skip.

### SQLX-06 — Export/deletion requires durable workflow and restore semantics
**Evidence:** R-79–R-82 and R-193–R-199 require export scope, deletion workflow states, audit, media/cache/backup propagation, and deletion reapplication after restore. P2 DB-16 identifies the domain; SQL draft has no export/deletion job/request tables.

**Required preparation:** Define request/job state machines, category-level disposition ledger, worker claim/retry state, generated artifact access/expiry, legal-hold representation (subject to D-05), media object handling, cache invalidation, and a restore-time tombstone/reapplication mechanism. Retention durations remain unapproved and must not be invented.

### SQLX-07 — Server-side feature activation has no concrete source of truth
**Evidence:** R-60–R-65 and R-170 require progressive activation and direct API denial when disabled. P2 DB-20 refers to an existing or new feature flag source to be inventoried; SQL draft contains no such contract.

**Required preparation:** Identify existing repository/remote configuration source and its environment boundary. Specify server enforcement and default-deny behavior. Do not assume a Flutter-only flag is a security control.

### SQLX-08 — Domain-specific command/query coverage is not yet complete
**Evidence:** Security/RPC review defines commands for core identity, invitations, relationships, publications and executions. It does not define equivalent command/query contracts for goals, proposals, measurements, export, deletion, calendar, preferences, or statistics.

**Required preparation:** Reconcile the P3 command/query catalogue against every P2 aggregate. For every operation specify actor derivation, authorization predicate, validation, lock order, transaction effects, idempotency, typed errors, pagination/filtering and response projection. Statistics must remain derived/read-only and must not block execution writes.

### SQLX-09 — Revocation access matrix must include every new domain and derivative
**Evidence:** R-77, R-87, R-97 and R-139 require Coach access to personal data/derived aggregates to end at revocation. P2 DB-25 explicitly calls for post-revocation access coverage.

**Required preparation:** Produce a resource-by-resource matrix covering profile fields, goals, proposals, measurements, statistics, calendar/personal schedule, notifications, exports, media, cached projections and historical snapshots. Distinguish Athlete-owned history from Coach-owned source records. Include direct table/API, signed URL, notification-open, export and cache paths.

### SQLX-10 — Static review is not database validation
**Evidence:** The current branch contains design SQL and manual/commented RLS guidance; this work has not executed a PostgreSQL/Supabase environment or run independent-account policies/concurrency tests.

**Required preparation:** Before implementation authorization, establish a disposable database matching the supported Supabase/PostgreSQL version, reconcile remote schema/migration/grant/RLS/Storage/function parity, replay the full migration chain, and execute independent-identity RLS, SECURITY DEFINER, concurrency, retry, restore and legacy regression tests. Record exact environment/version and evidence. No claim of passing is made here.

## 4. Cross-document inconsistencies and decisions to reconcile

1. **Profile and preferences:** P2 describes a profile aggregate but the SQL identity table is only a shell. P3 and P4 must agree on field names, editability and visibility before schema closure.
2. **Statistics:** P2 correctly treats statistics as derived; P3 must identify canonical source queries and effective-value rules without introducing a second source of truth.
3. **Calendar:** Publication schedule snapshot and Athlete personal schedule must never share a mutable record or permission boundary.
4. **Notifications:** Notification rows may persist historically, but every open/action must re-authorize the target resource after revocation or withdrawal.
5. **Deletion and backups:** D-05 prevents choosing retention durations or legal disposition without approval. Technical workflow can be specified, but final retention policy remains an external gate.
6. **Feature activation:** A server-side gate is required; the actual configuration source must be discovered rather than presumed.

## 5. Updated preparation work order

1. Close DB-01–DB-26 with explicit Resolved / Design change required / External gate / Not applicable dispositions and supporting rationale.
2. Add field-level data dictionaries for profile/preferences, goals/proposals, measurements/revisions, calendar, export/deletion, notification, audit and idempotency/outbox.
3. Extend the schema proposal only after aggregate ownership and lifecycle are stable; keep all additions review-only.
4. Extend the RPC/query catalogue and authorization matrix to all aggregates and derived resources.
5. Complete row-level R-01–R-233 traceability and link each requirement to specific acceptance/test IDs and design sections.
6. Complete P4 field-level UX acceptance and P5 task/dependency/test handover.
7. Keep external gates D-05/D-07/D-09/D-10 visible. Keep PR Draft and implementation unauthorized until the user separately changes scope.

## 6. Review disposition

**P2 remains In progress. P3, P4 and P5 remain In progress. Overall status remains NOT READY FOR IMPLEMENTATION.**

This document records static design findings only. It does not authorize implementation, migration creation/application, production access, deployment, merge, or PR conversion from Draft.

## 7. Core lifecycle cross-review disposition — 2026-12-17

The review is extended from table presence to state/authorization/transaction consistency. Controlling references: P2 §19, P3 §19, P4 §20 and verification §12.

| Review area | Consistency finding | Required closure evidence | Status |
|---|---|---|---|
| Mapping lifecycle | Archive/reactivation needs stable identity and active-only Coach/Athlete uniqueness | Physical constraint + serialized reactivation + MAP-001/002 | Design direction recorded; implementation proof pending |
| Invitation lifecycle | Seven-day expiry, resend-same-token, recipient verification, competing invite invalidation and terminal timestamp integrity form one state machine | Transition constraint/RPC matrix + INV-014–017 | Design direction recorded; implementation proof pending |
| Relationship revocation | Must serialize against execution mutation; freeze wins only if revoke commits before save/complete | Lock graph + REL/EXE-023/024 | Design direction recorded; implementation proof pending |
| Publication | Preview non-persisting; commit revalidates codec/source; snapshots immutable; version allocation serialized | Snapshot schema/immutability matrix + PUB-011–013 | Design direction recorded; implementation proof pending |
| Execution | Frozen InProgress remains unique; child mutations parent-locked; corrections target same execution and allowlisted paths | Constraints/RPC path matrix + EXE-022–027 | Design direction recorded; implementation proof pending |
| Notification/outbox | Business event atomic with successful operation; delivery separate, retryable and fenced | Event matrix + NOT-006–008/OPS-005 | Design direction recorded; implementation proof pending |
| Export/deletion | Export separate from deletion; restore reapplies deletion disposition before access | Category graph, D-05 approval + EXP-004/005/DEL-004 | External privacy gate remains open |
| RLS/security | Every resource has role/lifecycle projection; no direct authenticated DML; replay and signed URL paths reauthorize | Independent-account RLS/Storage tests + SEC-008/009/IDEM-004 | Runtime proof pending |

This review does not certify PostgreSQL validity, Supabase grants/RLS, Storage policies, concurrency or provider behavior. SQL/RPC files remain review drafts.

## 8. Updated SQLX-01–SQLX-10 disposition after P2/P3/P4 reconciliation

| Finding | Current disposition | Remaining gap / gate | Readiness status |
|---|---|---|---|
| SQLX-01 MVP schema coverage | Conceptual relation inventory now covers CoachProfile/preferences, goals/proposals, measurements/revisions, personal schedule, export/deletion ledger, derived statistics, feature assignments and media revisions (P2 data dictionary §10) | Physical relation/column types and constraints must be reviewed against UX-01–03, measurement catalogue and D-05 | Design coverage expanded; physical schema not approved |
| SQLX-02 Profile identity shell | CoachProfile/AthleteProfile/Customer/Auth boundaries and local Coach profile candidate fields documented | AthleteProfile field allowlist and invitation claim/creation flow unresolved | Product/identity gate |
| SQLX-03 Measurement correction | Append-only measurement revisions, void semantics, effective values and query contracts documented | Measurement type/unit/precision catalogue and cross-author correction policy require approval | Domain contract gate |
| SQLX-04 Goals/proposals | Separate aggregates, statuses, acceptance atomicity and field-diff proposal model documented | Goal category/unit catalogue remains bounded to approved product fields | Design disposition recorded |
| SQLX-05 Calendar | Three distinct schedules and date/time semantics documented; personal schedule delete not assumed | UX-01/route integration only; R-123 field/action scope must remain narrow | Design disposition recorded |
| SQLX-06 Export/deletion | ExportJob, DeletionRequest, category ledger, artifact auth and restore reapplication documented | D-05 legal basis/retention/backup policy remains external | External privacy gate |
| SQLX-07 Feature activation | Repository inventory found billing entitlements but no general Coach–Athlete feature-flag service; P2/P3 recommend independent server-side default-deny assignments | Operator role, environment config and runtime evaluation need implementation proof | Design disposition recorded; runtime proof pending |
| SQLX-08 Command/query coverage | P3 §16, §19 and §21 cover core and remaining aggregate operations, authz, locks, events, typed errors and query rules | Final physical RPC names/SQL types follow implementation schema review | Design disposition recorded |
| SQLX-09 Revocation access | P2 §19.2 provides resource × actor × lifecycle matrix; P3 and P4 reauthorization/cache rules align | Independent-account RLS, Storage, export and cache tests remain Not run | Design coverage recorded; runtime proof pending |
| SQLX-10 Static-only review | Explicitly preserved as a limitation | PostgreSQL/Supabase replay, catalog, RLS, grants, Storage, concurrency and remote parity not verified | External implementation preflight gate |

The cross-review now supports design handover for the covered aggregates, but it does not certify the SQL draft as executable or complete. No migration or database operation has been run.



## 9. Cross-review after adopted product decisions — 2026-12-17

This section supersedes prior SQLX status wording where PD-UX-01–PD-UX-03 are described as unresolved product gates.

| Finding | Adopted disposition | Remaining technical evidence | Status |
|---|---|---|---|
| SQLX-01 MVP schema coverage | Conceptual aggregates remain the P2 design baseline; publication media is excluded from MVP. | Physical tables/types/constraints must be finalized from approved P2/P3 contracts and validated in disposable PostgreSQL. | Design baseline established; runtime pending |
| SQLX-02 Profile identity shell | Invite-first; reuse AthleteProfile linked to accepting Auth user or atomically create one. No unlinked-profile discovery/claim/auto-merge. | Unique Auth-user link, transaction and RLS proof. | Product decision adopted; technical proof pending |
| SQLX-03 Measurement correction | Append-only revisions, void semantics, effective values and query contracts remain. | Measurement catalogue/precision and correction authorization implementation must be tested. | Design contract; technical proof pending |
| SQLX-04 Goals/proposals | Separate aggregates and proposal lifecycle remain. | Physical constraints and transactional acceptance proof. | Design contract; technical proof pending |
| SQLX-05 Calendar | Three distinct schedules and date/time semantics remain. | Physical schema, date/time boundary and authorization tests. | Design contract; technical proof pending |
| SQLX-06 Export/deletion | Export and deletion remain separate with category ledger and restore reapplication. | D-05 legal retention/deletion/backup approval before production activation. | Design contract; external gate |
| SQLX-07 Feature activation | Separate server-side default-deny feature assignments; billing entitlements are not reused. | Operator configuration and server-side evaluation tests. | Design contract; technical proof pending |
| SQLX-08 Command/query coverage | P3 operation-level command/query, lock, event, error and pagination contracts remain. | Final RPC signatures/SQL types and contract tests during implementation. | Design contract; technical proof pending |
| SQLX-09 Revocation access | P2 resource × actor × lifecycle matrix and P3/P4 cache/re-authorization contracts remain. | Independent-account RLS, cache and negative API tests. | Design contract; technical proof pending |
| SQLX-10 Static-only review | No runtime claim is made. | Remote parity, migration replay, grants, RLS, Storage (existing backup only), RPC and concurrency checks. | Pre-migration technical gate |

### MVP media boundary
No Coach–Athlete publication media relation, upload RPC, signed URL resolver or publication media Storage policy is required for MVP. Existing backup Storage is outside this exclusion. The prior immutable private media design remains future-scope guidance only.

The cross-review supports conditional implementation planning. It does not certify the SQL/RPC drafts as executable or the target Supabase project as schema-compatible.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates and are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.

## 11. CA-03/CA-04 physical-design proposal handover — 2026-12-18

Added **`docs/coach-athlete-ca03-ca04-physical-design-proposal.md`** to translate the authoritative logical contract into a reviewable physical design for the bounded identity/mapping slice.

The proposal corrects the invite-first model by removing Profile/Mapping dependencies from Pending invitations, preserving immutable Coach/Customer context, binding mapping only during verified acceptance, and retaining composite relationship integrity. It also specifies the proposed RLS/grant boundary, RPC transaction responsibilities, migration order and explicit PHY-01–PHY-08 technical gates.

**Cross-review disposition:** the original `docs/sql/coach-athlete-schema-review.sql` remains incompatible and non-executable. The new proposal is a design handover only; it is not final DDL, PostgreSQL validation, migration approval or runtime evidence. CA-02, Auth canonicalization, Customer hard-delete behavior and least-privilege function ownership must be validated before executable migrations.
