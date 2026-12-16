> **Phase boundary clarification (2026-12-16):** This is a future implementation-sequencing reference, not the current project activity. The current authorized work is documentation/design preparation only, governed by [coach-athlete-preparation-roadmap.md](coach-athlete-preparation-roadmap.md). Do not execute migrations, write application code, deploy Supabase objects or configure providers as part of P0–P5. The implementation milestones below are future planning material and do not indicate that implementation has started.

# Coach–Athlete Technical Implementation Plan

> **Status:** Planning baseline — proposed execution sequence, not implementation evidence  
> **Product baseline:** `docs/coach-athlete-experience.md`  
> **Schema proposal:** `docs/sql/coach-athlete-schema-review.sql`  
> **Security/RPC proposal:** `docs/sql/coach-athlete-security-rpc-review.md`  
> **Last updated:** 2026-12-16

## 1. Purpose and phase boundary

**M0 reconnaissance report:** [coach-athlete-m0-technical-baseline.md](coach-athlete-m0-technical-baseline.md). The report records verified repository evidence and remaining inspection gaps.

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

**Gate:** Initial M0 reconnaissance is documented in `docs/coach-athlete-m0-technical-baseline.md`. The repository-side migration/Storage/Edge Function inventory and the custom-exercise, workout codec and execution persistence follow-up are complete in `docs/coach-athlete-m1-preparation.md`. Remote Supabase parity and local database execution remain external validation gates; they are not represented as passed.


### M1 Preparation — Repository inventory and migration readiness (completed)

**Goal:** Complete repository-side discovery before the first executable identity/mapping migration.

**Deliverable:** [M1 preparation inventory](coach-athlete-m1-preparation.md).

**Completed evidence**
- All seven repository SQL migrations reviewed at inventory level, including the billing-detail extension.
- Storage bucket and owner-folder policy baseline identified.
- Configured Edge Functions and unconfigured source directories identified as a pre-existing deployment/configuration gap.
- Custom exercise model/repository boundary verified: Coach-owned soft references in the legacy entity store; no custom-exercise media field/path found in the inspected model.
- Workout routine codec schema/version and legacy phase/week compatibility behavior inspected.
- Existing targeted workout/execution regression-test files and legacy execution persistence methods identified.
- Identity/mapping migration checklist and deny-by-default security checklist documented.

**Exit assessment:** Repository-side preparation is complete. The following gates remain before M1 implementation and must not be inferred from repository inspection: remote Supabase migration/schema/policy parity; a working disposable Supabase/PostgreSQL runtime; execution of migrations, pgTAP/RLS and independent-session concurrency tests. Existing `coach_entities_rls.sql` is commented manual guidance, not an executed automated test.

**Boundary:** M1 Preparation is complete. M1 Database Foundation and Identity Mapping implementation is not complete and remains blocked until its database validation environment and baseline are available. No executable migration has been created or applied.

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

Initial M0 reconnaissance is recorded. The next action is **M1 preparation**: complete the migration/Storage/Edge Function inventory, inspect all plan JSON and execution write paths, establish local Supabase/PostgreSQL validation, and prepare the identity/mapping migration checklist. Do not author/apply executable migrations until the exact deployed baseline and local test environment are verified.

## 11. Change control

This plan is subordinate to the approved product baseline. Any change to user-visible behavior, lifecycle, authorization, retention, data ownership or MVP scope must be recorded as an explicit product decision before implementation. Pure implementation choices may be adjusted when repository evidence requires it, provided they preserve the approved behavior and security invariants.


## 12. M0 reconnaissance — repository evidence (2026-12-16)

**Status:** Initial static inspection completed for the principal persistence, identity, routing and CI integration points. This is repository inspection, not execution of the application or database tests.

### 12.1 Corrected current architecture baseline

The README's opening statement that Supabase is used for authentication only is stale/inconsistent with the more specific architecture documents and implementation.

The authoritative current description is:
- `docs/sync-strategy.md`: Supabase `public.coach_entities` is the cloud source of truth for Coach business entities; writes are online-required and remote-first.
- `docs/data-catalog.md`: Drift `LocalEntities` is a per-user cache, replaced per entity type after cloud pull.
- `lib/core/remote/coach_entities_remote.dart`: PostgREST CRUD for `coach_entities` using anon key + authenticated user JWT.
- `lib/core/sync/offline_repository_support.dart`: remote upsert/soft-delete occurs before Drift cache write; no offline write outbox.
- `lib/core/remote/coach_entities_sync_coordinator.dart`: pull on sign-in/resume with safeguards around one-shot migration.

**Planning correction:** The Coach–Athlete domain must not introduce a second synchronization model or reinterpret the existing product as purely local-first. It should extend the existing Supabase-backed application while keeping relational collaboration data separate from owner-scoped JSONB entities.

### 12.2 Verified implementation surfaces

| Concern | Repository evidence | Finding / implication |
|---|---|---|
| Auth bootstrap | `lib/core/auth/supabase_bootstrap.dart` | Supabase Auth is initialized centrally; current user is exposed from the authenticated session. |
| Existing cloud entity model | `supabase/migrations/20261003200000_coach_entities.sql` | `coach_entities` uses PK `(user_id,type,id)`, JSONB payload, soft-delete and owner-only RLS. |
| Existing schema extension | `supabase/migrations/20261020085353_coach_entities_customer_maximal.sql` | The allowed entity type list is extended by a later migration; future migrations must preserve ordering and current constraints. |
| Local cache | `lib/core/storage/app_database.dart` | Drift schema version 3 contains `LocalEntities`; prior outbox tables were dropped and are not an active sync mechanism. |
| Remote write boundary | `lib/core/sync/offline_repository_support.dart` | Remote write is attempted before local cache update; writes require an authenticated user and online status. |
| Remote sync | `lib/core/remote/coach_entities_sync_coordinator.dart` | Pull replaces Drift rows per entity type; app resume/sign-in are synchronization triggers. |
| Customer repository | `lib/features/customers/data/customer_repository.dart` | Customer records are serialized as JSON payloads in the existing entity model; no relational FK from new tables can target a Customer row. |
| Workout plan DTO | `lib/features/workouts/data/workout_plan_api_model.dart` | Plan has string IDs, `customerId`, `userId`, plan metadata and `planData`; `planData` accepts legacy String or Map JSON representations. |
| Workout plan repository | `lib/features/workouts/data/workout_plan_repository.dart` | Plans are stored as `workoutPlan` entities; `customerId` is also the cache scope; updates merge JSON payload fields. |
| Execution service | `lib/features/workouts/domain/session_execution_service.dart` | Session executions are read/written through the plan repository and collected across plans; current execution storage is nested in plan data. |
| Routing | `lib/core/routing/app_routes.dart` and `lib/core/routing/go_router_config.dart` | Current route tree is Coach-centric; no Coach/Athlete capability resolver is evidenced in these inspected route definitions. |
| Supabase local config | `supabase/config.toml` | Local Supabase config exists; current declared functions are billing/access related, not Coach–Athlete domain functions. |
| Database security test | `supabase/tests/coach_entities_rls.sql` | Existing RLS script is manual/commented assertions for owner isolation, not an automated pgTAP suite. |
| CI | `.github/workflows/flutter-ci.yml` | Flutter 3.35.6; static analysis and sharded unit/widget tests. Paths-ignore excludes Markdown/docs-only changes. |

### 12.3 Data compatibility constraints

1. **Customer identity:** Customer ID is a string in the JSON entity and is not a PostgreSQL row key. The relational mapping must retain the exact legacy Customer ID and Coach Auth UUID, and every RPC must verify the corresponding owner-scoped `coach_entities` Customer row at operation time.
2. **No automatic identity linking:** Existing Customer email is not sufficient evidence to link an Auth user or AthleteProfile. Mapping remains an explicit operation.
3. **Plan identity:** Preserve existing string WorkoutPlan IDs. The new publication must reference the source plan ID and snapshot its content; it must not rely on a live FK to a mutable JSONB entity.
4. **Plan payload normalization:** `planData` can be a JSON string or a map at the API boundary. Snapshot extraction must normalize both forms and reject malformed/incomplete data rather than silently publishing an empty snapshot.
5. **Execution history:** Existing session execution data is nested in `planData.sessionExecutions` and uses a legacy model. Migration must be conservative and must not infer missing performed-set values or completion evidence.
6. **Local cache boundary:** The new relational domain is not automatically part of the existing `OfflineEntityType` cache. Decide deliberately which read models, if any, are cached locally; do not write relational collaboration records into generic `coach_entities`.
7. **Authorization boundary:** Existing owner-only RLS for `coach_entities` must remain unchanged. Athlete access to publications/executions must be granted through the new relational schema and narrowly scoped RPC/RLS design, not by broadening Customer entity policies.

### 12.4 M0 findings and design risks

| Finding | Severity | Required response before / during M1 |
|---|---|---|
| README architecture statement conflicts with sync strategy/data catalog and implementation | Medium | Correct README in a separate documentation-only change after confirming no newer architecture decision supersedes the detailed docs. |
| Existing Customer has no relational table/FK | High | Keep explicit mapping table; validate Customer ownership through `coach_entities` inside RPC. |
| Current execution is embedded in mutable plan JSON | High | Define extraction and legacy read-only compatibility; no destructive migration or guessed conversion. |
| Current plan payload accepts multiple `planData` representations | High | Add canonical snapshot mapper and fixture-based tests for supported legacy shapes. |
| Existing Coach route tree has no evident capability-aware branch | High | Add a capability-aware routing/application boundary without making Coach and Athlete mutually exclusive. |
| Existing database test is manual, not pgTAP | High | Establish local Supabase test workflow and automated RLS/RPC tests before enabling feature flows. |
| Current Supabase config contains no Coach–Athlete function entries | Medium | Add function configuration only when actual Edge Functions are introduced; database RPCs remain migrations. |
| Docs-only PR changes are excluded from Flutter CI | Low | Expected for documentation changes; technical implementation PRs must trigger relevant checks. |

### 12.5 M0 exit status

**Initial inspection: complete for the paths listed above. Full M0 exit: not yet complete.**

Still required:
- Inspect the full Customer and execution model definitions, serializer/codec behavior and representative fixtures.
- Inventory all Supabase migration filenames and existing policies/functions/storage buckets, not only the known Coach entities migrations.
- Inspect route redirect/auth guard behavior and app-level dependency injection/service construction.
- Inspect test inventory for Customer, WorkoutPlan, execution, sync and routing regression coverage.
- Confirm the supported local Supabase CLI/test workflow and whether the local Docker stack is available to the development environment.

No application code, database migration or Supabase project was modified or tested during this reconnaissance.


## 13. M1 preparation inventory — 2026-12-16

Repository-side inventory has been recorded in [coach-athlete-m1-preparation.md](coach-athlete-m1-preparation.md). It confirms the seven-file migration chain, configured and unconfigured Edge Function directories, the private `user-backups` Storage bucket and its owner-folder policies, and the workout routine/execution compatibility surface.

This closes the repository directory inventory portion of M1 preparation for the inspected branch. It does **not** close remote Supabase migration/schema parity, local Docker/Supabase runtime availability, exhaustive codec/fixture review, custom-exercise/media lifecycle review, or complete execution mutation call-site review.

**M1 implementation gate remains closed:** no executable identity/mapping migration may be authored/applied until the remaining preparation evidence and a working disposable PostgreSQL/Supabase validation environment are available. No database or application tests are claimed as run.

## 12. M0 findings incorporated — 2026-12-16

The repository inspection confirms that Supabase `public.coach_entities` is already the cloud source of truth for Coach business entities; Drift is a per-user cache. The README statement that Supabase is used for authentication only is inconsistent with the implementation and the detailed architecture docs. The existing `coach_entities` table is JSONB/document-oriented with owner-only RLS and soft references, not a normalized shared domain.

The current Customer is a Coach-owned record. WorkoutPlan stores nested `planData` JSON and legacy SessionExecution data remains embedded there. Existing execution semantics (planned/completed/skipped; string reps/load; no explicit unit/RPE) differ from the approved Athlete execution model. New AthleteProfile, relationship, publication and execution aggregates must remain separate; existing Customer ownership/RLS must not be broadened.

See the M0 report for evidence paths, compatibility mapping, risks and remaining gates. M0 is sufficient to inform planning but does not establish migration readiness or claim runtime validation.
