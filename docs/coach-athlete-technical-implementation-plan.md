# Coach–Athlete Technical Implementation Plan

> **Status:** Planning baseline — proposed execution sequence, not implementation evidence  
> **Product baseline:** `docs/coach-athlete-experience.md`  
> **Schema proposal:** `docs/sql/coach-athlete-schema-review.sql`  
> **Security/RPC proposal:** `docs/sql/coach-athlete-security-rpc-review.md`  
> **Last updated:** 2026-12-16

## 1. Purpose and phase boundary

This plan translates the approved Coach–Athlete product baseline into an implementation sequence, technical work packages, dependencies, and verifiable exit criteria.

Product refinement is closed. This document does not reopen approved product decisions and does not authorize implementation shortcuts that weaken them. Where a technical choice is not yet validated, it is explicitly identified as a planning assumption or implementation gate.

The schema and security documents are review drafts. They are not executable migrations and must not be applied to a shared or production Supabase project as-is. No SQL, RLS policy, RPC, Edge Function, Flutter flow, or migration is claimed to be implemented by this plan.

## 2. Delivery principles

1. **Backend authority:** Auth identifies the caller; PostgreSQL/RLS and narrow RPCs authorize each operation.
2. **Incremental vertical slices:** Each milestone must leave a coherent, testable increment rather than a large unverified batch.
3. **Preserve legacy behavior:** Keep `coach_entities` owner-only and preserve Customer identifiers and existing Coach workflows.
4. **No implicit data conversion:** Customer-to-AthleteProfile mapping is explicit; do not infer identity or fabricate historical execution data.
5. **Immutable history:** Publications are snapshots; completed executions are corrected through append-only revisions.
6. **Concurrency is a correctness requirement:** Unique constraints, deterministic lock order, optimistic versioning and idempotency are validated with database tests.
7. **No client-side trust:** Never expose service-role credentials or accept actor identity from client-supplied user IDs.
8. **Operational dependencies remain visible:** Privacy/retention approval, email provider configuration and workload/SLO targets must not be silently invented.

## 3. Architecture workstreams

| Workstream | Responsibility | Main deliverables |
|---|---|---|
| Database domain | Relational persistence, constraints, indexes, state transitions | Versioned migrations, constraints, database tests |
| Authorization | RLS, grants, authorization helpers, transactional RPCs | Policy migrations, RPC contracts and security tests |
| Server operations | Invitation email, notification delivery, media access, outbox processing | Edge Functions/workers, retry and lease handling |
| Flutter application | Coach and Athlete journeys, routing, repositories, state management | Screens, application services, typed API models |
| Legacy compatibility | Customer mapping and historical execution compatibility | Explicit mapping flow, migration/reconciliation tooling |
| Quality and operations | CI, observability, recovery, privacy and rollout | Automated test gates, runbooks, rollout/rollback plan |

These are responsibility boundaries, not a mandate to introduce additional infrastructure or services without evidence that the current Supabase deployment requires them.

## 4. Milestone sequence

### M0 — Technical baseline and repository reconnaissance

**Goal:** Confirm the implementation surface and remove avoidable uncertainty before schema implementation.

**Tasks**
- Re-read the current Flutter data model, repositories, routing, Supabase bootstrap and Drift/offline persistence paths.
- Locate all reads/writes of `coach_entities`, Customer identifiers, workout plans and embedded `sessionExecutions`.
- Inventory Supabase migrations, generated types, existing RLS policies, Edge Functions, Storage buckets and CI workflows.
- Record current package/runtime versions and supported deployment environments.
- Trace the current plan JSON shape and custom exercise/media references to the publication snapshot requirements.
- Produce a compatibility matrix: existing behavior, new domain behavior, migration impact and regression tests.

**Deliverables**
- Repository implementation inventory.
- Legacy data and API compatibility map.
- Technical unknowns/risk register updated with file paths and evidence.

**Exit criteria**
- Every proposed integration point is tied to an existing repository component or explicitly marked as new.
- No migration is written against assumed table names or JSON shapes that have not been inspected.
- Existing Coach flows and data ownership boundaries are documented.

**Gate:** M0 is complete only after repository inspection; the product/schema documents alone are not sufficient evidence.

### M1 — Database foundation and identity mapping

**Goal:** Introduce the minimum relational foundation without changing existing Coach behavior.

**Tasks**
- Convert the schema proposal into ordered, versioned Supabase migrations.
- Review every FK, uniqueness rule, check constraint, partial index and deletion behavior against PostgreSQL semantics.
- Create `athlete_profiles` and explicit Coach Customer-to-AthleteProfile mappings.
- Define safe creation/linking rules for AthleteProfile with nullable Auth user association.
- Add constraints preventing duplicate mappings and invalid identity links.
- Define migration/backfill strategy that preserves legacy Customer IDs and does not auto-link by email.
- Add rollback/forward-repair notes for each migration.

**Deliverables**
- Migration set for identity and mapping foundation.
- Database schema tests.
- Mapping reconciliation report/query and operational instructions.

**Exit criteria**
- Migrations apply cleanly to a disposable database initialized from the supported Supabase baseline.
- Constraints reject duplicate or cross-owner mappings.
- Existing `coach_entities` schema and owner-only policy are unchanged.
- No legacy Customer is automatically converted or linked without an explicit mapping decision.

**Gate:** Do not proceed to invitation flows until M1 migrations and database tests pass.

### M2 — Invitations, relationships and authorization boundary

**Goal:** Deliver secure relationship establishment and revocation as backend-owned state transitions.

**Tasks**
- Implement invitation, relationship and athlete-block persistence.
- Implement RLS, grants and narrowly scoped authorization helpers.
- Implement invitation create/list/reject/revoke/accept RPCs.
- Enforce verified, case-insensitive recipient email matching and seven-day server-side expiry.
- Enforce AthleteProfile-first, invitation-second lock order.
- Ensure first successful acceptance creates one Active relationship and invalidates competing Pending invitations atomically.
- Ensure active relationships block new invitations and stale invitations cannot become valid again.
- Implement relationship revocation and execution-freeze hook contract (execution table integration may be completed in M4).
- Add audit and idempotency behavior for all mutating operations.
- Add server-side email delivery through an adapter and outbox worker; provider configuration remains environment-specific.

**Deliverables**
- Relationship/invitation migrations and RPCs.
- RLS and authorization tests.
- Email/outbox worker and delivery configuration contract.
- Typed domain error/result contract.

**Exit criteria**
- Unauthorized actors cannot enumerate or mutate other users' invitations, profiles or relationships.
- Email mismatch, unverified identity, expired/revoked/rejected/invalidated token, self-relation, active relationship and block conditions are rejected.
- Concurrent acceptances result in at most one Active relationship.
- Expiration is persisted without an exception rolling back the Expired transition.
- Retry with same idempotency key and payload returns the original result; changed payload is rejected.

**Gate:** No Flutter invitation UI is considered complete until backend authorization and concurrency tests pass.

### M3 — Immutable workout publications and media references

**Goal:** Make coach prescriptions available as athlete-specific immutable versions.

**Tasks**
- Implement publication persistence and version allocation.
- Build a canonical snapshot mapper from the inspected legacy plan JSON model.
- Define and version the snapshot schema; include all fields required to render historical prescriptions independently of mutable source records.
- Implement create/withdraw publication RPCs and supersession transaction.
- Enforce one current Published version per relationship/source plan.
- Bind every publication to one relationship and one athlete.
- Implement immutable media revision references and private Storage access.
- Ensure object keys are not reused and signed URLs are short-lived.
- Add notification outbox event for publication.
- Define start/end date enforcement for new execution starts.

**Deliverables**
- Publication migrations and RPCs.
- Snapshot schema/version documentation and mapping tests.
- Private media access implementation.
- Publication notification event contract.

**Exit criteria**
- Source plan edits do not change existing publication snapshots.
- Republish creates a new version and supersedes the previous current version atomically.
- Historical media references resolve to the intended immutable object revision.
- A publication cannot be read by an unrelated athlete or coach.
- Withdrawn/superseded publications cannot start new executions.

**Gate:** Do not enable athlete plan viewing until snapshot completeness, authorization and media access tests pass.

### M4 — Execution lifecycle, persistence and history

**Goal:** Capture athlete execution independently from prescription, with safe resume and immutable completion history.

**Tasks**
- Implement execution, exercise, performed-set and revision persistence.
- Implement start/resume/save/complete/abandon/revise RPCs.
- Enforce one non-frozen InProgress execution per athlete/publication/logical session.
- Bind execution to exact publication version and stable logical session key.
- Validate performed-set rules: positive integer reps; optional non-negative load with explicit kg/lb; optional RPE 0–10 in 0.5 increments; no RIR.
- Validate exercise Completed/Skipped states and extra-exercise rules.
- Add optimistic concurrency using row version and idempotent retries.
- Implement append-only corrections for Completed executions; verify revision target ownership and field-path allowlist.
- Integrate relationship revocation with atomic freeze of all InProgress executions.
- Ensure withdrawal/supersession permits existing InProgress execution to resume while relationship remains Active, but prevents new starts.
- Add volume aggregation grouped by load unit; missing load remains missing, not zero.

**Deliverables**
- Execution migrations and RPCs.
- Execution state transition and validation tests.
- Revision history read model.
- Aggregation contract and tests.

**Exit criteria**
- Concurrent starts cannot create duplicate InProgress executions.
- Retry/resume does not duplicate executions, exercises or sets.
- Invalid reps/load/RPE/state combinations are rejected server-side.
- Completed execution content cannot be directly mutated.
- Revisions are append-only and auditable.
- Revocation serializes against save/complete: writes either commit before revocation or fail after it; frozen executions are read-only to the athlete and inaccessible to the former Coach.

**Gate:** Do not release execution capture until lifecycle, concurrency, revision and revocation race tests pass.

### M5 — Flutter integration and end-to-end journeys

**Goal:** Expose the backend domain through coherent Coach and Athlete workflows.

**Tasks**
- Add capability-aware navigation for accounts that can be both Coach and Athlete.
- Implement Coach invitation and relationship management flows.
- Implement Athlete invitation inbox and accept/reject flows.
- Implement Coach publication flow and Athlete publication/history views.
- Implement execution start/resume/save/complete/abandon and correction history.
- Add typed API models and repository/service boundaries consistent with existing project conventions.
- Keep Customer management on the existing owner-scoped path; do not broaden `coach_entities` access.
- Define offline behavior explicitly: new collaboration writes require online connectivity in v1; no offline outbox is introduced.
- Add loading, empty, expired, revoked, conflict, retry and permission-denied states.

**Deliverables**
- Flutter feature modules/screens/services.
- Routing and capability handling.
- Widget, unit and integration tests.
- Updated user-facing error handling.

**Exit criteria**
- Coach and Athlete journeys work for a dual-capability account without role collision.
- UI cannot bypass backend authorization.
- Revoked relationship and stale invitation states are reflected correctly after refresh/retry.
- Existing Coach customer and plan workflows pass regression tests.
- No service-role credential or privileged token is present in the Flutter bundle.

**Gate:** End-to-end acceptance requires a real Supabase test environment with RLS enabled, not mocked repository tests alone.

### M6 — Migration rehearsal, operational readiness and controlled rollout

**Goal:** Prove safe coexistence with legacy data and prepare a reversible release.

**Tasks**
- Run migration rehearsal against a sanitized copy or representative fixture set.
- Produce counts for mapped, unmapped, ambiguous and non-migratable legacy records.
- Verify that historical executions are migrated only when source data is sufficiently reconstructible; otherwise retain legacy read-only access according to the approved policy.
- Validate backup/restore and rollback/forward-repair procedures.
- Configure email sender/domain/provider, rate limits and delivery monitoring.
- Confirm privacy/retention approval, including media deletion, backup propagation and exceptions (D-05).
- Set numeric SLO, availability, RPO/RTO and workload targets based on deployment evidence (D-07/D-10).
- Execute security review and staged rollout with feature flags or equivalent release controls if supported by the existing application architecture.

**Deliverables**
- Migration rehearsal report.
- Rollout and rollback/forward-repair runbook.
- Operational dashboards/alerts and support procedures.
- Privacy/retention and email configuration sign-offs.

**Exit criteria**
- No unapproved automatic identity linking or fabricated history.
- Migration reconciliation has no unexplained data loss.
- Backup/restore and recovery procedures have been rehearsed.
- External operational decisions D-05, D-07, D-09 and D-10 are closed or explicitly accepted as release blockers by the accountable owner.
- Security and release acceptance criteria are met.

## 5. Cross-cutting technical requirements

### 5.1 Database and security
- All new domain tables have RLS enabled.
- Revoke broad table mutation privileges from `anon` and `authenticated`; grant only explicitly required reads.
- Every SECURITY DEFINER function has a fixed search_path, controlled owner, explicit grants and no caller-controlled actor identity.
- Use `auth.uid()` as the actor identity source.
- Avoid external network/provider calls inside database transactions.
- Validate ownership of every child row through its parent and relationship.
- Treat RLS as defense in depth; RPCs must still validate authorization and state transitions.

### 5.2 Transactions, concurrency and idempotency
- Mutations that span multiple aggregates use one database transaction.
- Preserve documented lock order for invitation acceptance and relationship revocation.
- Use database constraints as final concurrency guards.
- Use idempotency keys for retryable mutations and bind keys to canonical request hashes.
- Use optimistic row versions for execution writes.
- Outbox processing is at-least-once; workers must claim with owner + lease token + expiry, reclaim expired leases and reject stale acknowledgements.

### 5.3 Notifications and external services
- Email is invitation delivery only for the agreed MVP scope.
- In-app notifications cover invitations and new publications.
- Use a vendor-neutral email adapter; do not hardcode a provider into domain RPCs.
- Email provider, verified sender/domain and secrets are environment configuration, not repository constants.
- No push notifications, digests, reminders or realtime subscriptions are introduced in this plan.

### 5.4 Privacy and retention
- Do not invent retention periods.
- Separate technical deletion capability from the legal retention policy.
- Apply category-specific deletion workflows only after policy approval.
- Private media uses immutable object revisions and short-lived signed URLs.
- Audit data is not exposed through general client table access.

### 5.5 Offline and synchronization
- New Coach–Athlete collaboration writes are online-only in v1.
- Do not imply that Drift provides offline synchronization for this new domain.
- Existing offline behavior for legacy Coach features must remain unchanged unless separately approved.
- No realtime subscription requirement is introduced.

## 6. Required automated test strategy

| Layer | Required coverage |
|---|---|
| Migration/schema | Fresh apply, repeatability where supported, constraints, FK integrity, indexes, rollback/forward repair |
| RLS/security | Coach owner, linked Athlete, unrelated user, unauthenticated user, revoked party, dual-capability account |
| RPC contract | Valid transitions, invalid transitions, typed domain errors, idempotency replay and key reuse |
| Concurrency | Competing invitation acceptance, duplicate invitation creation, concurrent execution start, save vs revoke, complete vs revoke, publication version allocation |
| Data integrity | Child ownership, snapshot immutability, media revision binding, revision target validation, no cross-relationship references |
| Flutter | Unit/service, widget, routing/capability and error-state tests |
| End-to-end | Invitation through relationship, publication through execution, revoke/freeze, historical access boundaries |
| Regression | Existing Customer, workout plan, custom exercise and legacy execution behavior |

Tests must run against PostgreSQL/Supabase semantics for database guarantees. Mocks alone cannot establish RLS correctness, transaction isolation, partial unique-index behavior or race safety.

## 7. Dependency and decision register

| Item | Status | Impact / required action |
|---|---|---|
| D-01, D-02, D-03, D-04, D-06, D-08 | Product/technical direction resolved | Implement and verify against approved baseline |
| D-05 — privacy and retention approval | External decision pending | Release gate for retention/deletion policy |
| D-07 — numeric SLO/RPO/RTO | Requires infrastructure/workload evidence | Set targets before production readiness |
| D-09 — email provider/account/sender | Adapter direction defined; environment config pending | Configure provider and verified sender before invitation email rollout |
| D-10 — workload sizing | Workload model defined; numeric assumptions pending | Validate with pilot telemetry and infrastructure |
| Local Supabase/PostgreSQL test environment | Environment prerequisite | Provision or identify a disposable test environment before M1 validation |
| Legacy plan JSON and media inventory | Repository reconnaissance prerequisite | Inspect actual shapes before snapshot mapper and migration design |

No unresolved item is silently treated as approved. D-05, D-07, D-09 and D-10 may be progressed in parallel with implementation, but their required release gates remain in force.

## 8. Proposed implementation order and parallelism

The critical path is:

`M0 → M1 → M2 → M3 → M4 → M5 → M6`

Some work can proceed in parallel after its inputs are stable:
- Flutter screen wireframes and navigation analysis can begin after M0, but API integration waits for RPC contracts.
- Email adapter implementation can proceed alongside M2 once the outbox contract is fixed; provider configuration is environment-specific.
- Snapshot schema tests can be prepared during M1/M2 after the real legacy plan shape is inspected.
- Privacy, SLO and workload decisions can be pursued throughout delivery but must close before the relevant release gates.

Do not estimate calendar duration until M0 establishes repository scope, test-environment availability and delivery capacity.

## 9. Definition of technical planning completion

Technical Planning is complete when:
- M0 repository reconnaissance is documented.
- Each milestone has repository-level work items with dependencies and acceptance criteria.
- Proposed migrations and RPC contracts are reconciled with the actual Supabase project baseline.
- Test environment and CI strategy are identified.
- Risks and external decisions have owners and explicit release impact.
- The first implementation slice is small enough to build and validate end-to-end.

Technical Planning completion does not mean the feature is implemented, secure in production or ready for release.

## 10. Immediate next action

Start with **M0 — Technical baseline and repository reconnaissance**. Inspect the current Flutter and Supabase implementation before authoring executable migrations. The first output should be an evidence-based inventory and compatibility map, followed by a refined M1 implementation backlog.

## 11. Change control

This plan is subordinate to the approved product baseline. Any change to user-visible behavior, lifecycle, authorization, retention, data ownership or MVP scope must be recorded as an explicit product decision before implementation. Pure implementation choices may be adjusted when repository evidence requires it, provided they preserve the approved behavior and security invariants.
