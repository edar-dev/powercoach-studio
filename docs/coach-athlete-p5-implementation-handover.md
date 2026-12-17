# Coach–Athlete — P5 Implementation Handover & Readiness

**Status:** Handover framework draft  
**Scope:** Preparation outputs and future implementation planning only. No implementation is authorized.

## 1. Purpose

P5 assembles the reviewed product, database/security, backend/integration and Flutter/UX specifications into a traceable package that can be handed to an engineering workflow (including Cursor). It must prevent implementation agents from inventing product behavior, silently weakening security or treating design drafts as executed evidence.

## 2. Required source documents

| Artifact | Purpose | Current status |
|---|---|---|
| `coach-athlete-experience.md` | Product baseline, R-01–R-233, D-01–D-10 | Product refinement complete |\n| `coach-athlete-p2-data-dictionary.md` | Field inventory, ownership/sensitivity and DB issue dispositions | Design proposal; DB-01–DB-26 open |\n| `coach-athlete-sql-draft-cross-review.md` | Static schema/RPC cross-review | Findings recorded; no runtime validation |
| `coach-athlete-m0-technical-baseline.md` | Repository/architecture evidence | Complete |
| `coach-athlete-m1-preparation.md` | Migration, Storage, functions, codec and legacy execution inventory | Repository preparation complete |
| `coach-athlete-p2-database-security-design.md` | Data/security design | Draft; DB-01–DB-26 open |
| `coach-athlete-p3-backend-integration-design.md` | Backend command/event contracts | Draft; aggregate command/query coverage expanded, reconciliation open |
| `coach-athlete-p4-flutter-ux-design.md` | UX and client behavior | Draft |
| `coach-athlete-technical-implementation-plan.md` | Future implementation sequencing proposal | Historical planning draft; not the preparation roadmap |
| `sql/coach-athlete-schema-review.sql` | Proposed relational DDL | Review draft only |
| `sql/coach-athlete-security-rpc-review.md` | RLS/RPC/transaction design | Review draft only |

## 3. Traceability model

Every implementation backlog item must contain:
- unique task ID;
- linked requirement IDs (R-xx);
- linked decision IDs (D-xx), if applicable;
- design artifact/section;
- user journey/screen ID, where applicable;
- acceptance criteria;
- test level and test case IDs;
- dependencies and blockers;
- scope classification (MVP, deferred, non-goal);
- implementation notes separated from product requirements.

No task may introduce a new user-visible behavior without a linked requirement or an explicitly approved change.

## 4. Proposed implementation epics (future work)

These epics are a planning decomposition, not an authorization to start development.

| Epic | Scope | Depends on |
|---|---|---|
| EP-01 Identity and explicit Customer mapping | AthleteProfile identity and explicit mapping | P2 design closure; DB environment baseline |
| EP-02 Invitation and relationship lifecycle | Invitation, acceptance, block, revocation and authorization | EP-01; security design |
| EP-03 Publication and immutable snapshots | Snapshot mapping, versioning, media references | EP-02; source codec contract |
| EP-04 Athlete execution lifecycle | Start/resume/save/complete/abandon/revision | EP-03; execution schema and concurrency design |
| EP-05 Goals and measurements | Relationship goals/proposals, measurement events/revisions/voiding | EP-02; P2 domain design |
| EP-06 Statistics, calendar and dashboards | Descriptive statistics, Coach/Athlete calendars, context-scoped dashboards/search | EP-03/04/05; deterministic source contracts |
| EP-07 Notifications, media, export and deletion | Event routing, email/in-app, immutable media, export and deletion workflows | EP-02/03/04; D-05/D-09 and media contracts |
| EP-08 Flutter Coach/Athlete journeys | Navigation, screens, repositories, state/error handling across all MVP domains | Backend contracts and UX closure |
| EP-09 Legacy compatibility and rollout | Reconciliation, feature flags, rehearsal, regression and rollout | All prior epics; external release gates |

Vertical slicing and exact task ordering must be finalized only after P2–P4 closure and engineering review.

## 5. Test strategy required before implementation

### Product acceptance
- Requirement-level acceptance criteria for every R-01–R-233 in scope; use the verification catalogue as the initial case inventory.
- Coach, Athlete and dual-capability journey coverage.
- Expiry, rejection, revocation, blocking, withdrawal, supersession, abandonment and correction edge cases.

### Database and security
- Fresh migration chain and upgrade rehearsal.
- Schema catalog assertions for constraints, indexes, grants and RLS.
- pgTAP or equivalent role matrix for anonymous, Coach A, Coach B, Athlete A, Athlete B, dual-capability account and worker.
- Negative tests for cross-owner and cross-relationship access.
- Concurrency tests using independent DB sessions for invitation creation/acceptance, publication version allocation, execution start and revocation races.
- Outbox lease expiry, reclaim and stale-acknowledgement tests.
- Storage object privacy, exact revision and signed URL expiry tests if media is in scope.

### Backend contract
- Command authorization and typed error contract tests.
- Idempotency replay and payload mismatch tests.
- Optimistic concurrency/version conflict tests.
- Transaction atomicity and rollback tests.
- Retry, deduplication and external dependency failure tests.

### Flutter
- Unit tests for mapping/error/state behavior.
- Widget tests for screen states and validation.
- Integration tests against a real Supabase test environment with RLS enabled.
- Regression tests for existing Customer, WorkoutPlan and legacy session execution flows.
- No mock-only test suite may be treated as proof of RLS behavior.

### End-to-end
- Coach maps Customer, invites Athlete, Athlete accepts, Coach publishes, Athlete executes, Coach reviews, relationship is revoked and access is denied/frozen.
- Competing invitations and concurrent acceptances.
- Withdrawal/supersession while execution is in progress.
- Dual-capability account switching.
- Legacy unmapped and non-migratable records remain available through existing behavior.

## 6. External readiness gates

| Gate | Required evidence | Release effect |
|---|---|---|
| Remote Supabase parity | Authorized migration/schema/grant/RLS/function/Storage inventory | Blocks safe migration design finalization |
| Disposable DB runtime | Pinned CLI/runtime and clean stack health evidence | Blocks executable DB validation |
| D-05 privacy/legal | Approved retention/deletion/backup propagation matrix | Production blocker |
| D-07 SLO/recovery | Approved numeric SLI/SLO, availability, RPO/RTO and restore evidence | Production blocker |
| D-09 email | Provider/account/domain/sender/secrets/rate limits | Email delivery blocker |
| D-10 capacity | Low/base/high workload and tested capacity assumptions | Infrastructure sizing/release gate |
| Media contract | Approved private immutable revisions; source/attachment/format limits to be specified | Blocks media implementation details |
| Product scope | Explicit decision for any unresolved user-visible behavior | Blocks affected feature slice |

## 7. Cursor handover rules

The implementation agent must:
1. Read the product baseline, preparation roadmap and all phase artifacts before planning.
2. Treat R-01–R-233 and D-01–D-10 as authoritative unless a change is explicitly approved.
3. Read repository evidence reports before modifying existing code or data boundaries.
4. Keep `coach_entities` owner-only; do not add shared access to the legacy JSON store.
5. Never infer identity by email, migrate ambiguous execution facts or fabricate missing timestamps/units/RPE.
6. Treat SQL and security documents as design drafts until independently validated.
7. Make no destructive migration, production mutation or deployment without an explicit implementation authorization and environment safeguards.
8. Add automated tests with each implementation slice; include RLS and concurrency tests, not only Flutter mocks.
9. Record deviations, assumptions and new risks before proceeding; do not silently change product behavior.
10. Keep secrets server-side and never add service-role credentials to the Flutter app.
11. Preserve existing Coach workflows and run relevant regression suites.
12. Update traceability from requirement to code to tests.

## 8. Definition of ready for implementation

The preparation package is ready when:
- P0–P4 are complete and reviewed;
- all P2 schema/security issues are resolved or explicitly accepted as implementation gates;
- all backend commands/events and UI journeys have testable acceptance criteria;
- requirements-to-design-to-test traceability is complete;
- implementation epics/tasks have dependencies and estimates or estimation inputs;
- external gates have accountable owners and evidence requirements;
- no unresolved product decision is hidden in technical tasks;
- the engineering team explicitly accepts the handover package.

## 9. Definition of release ready (not part of preparation completion)

Release readiness additionally requires actual implementation, successful migration rehearsal, executed automated tests, security review, privacy/legal approval, operational configuration, backup/restore validation and staged rollout evidence. These cannot be claimed by this documentation phase.

## 10. Handover checklist

- [ ] Product baseline and decision register linked.
- [ ] Database/security design approved.
- [ ] Backend/integration contracts approved.
- [ ] Coach/Athlete UX and state matrices approved.
- [ ] Requirements traceability complete.
- [ ] Test strategy and acceptance catalogue complete.
- [ ] Implementation epics/tasks dependency-ordered.
- [ ] Risks, assumptions, issues and external dependencies assigned.
- [ ] Cursor handover brief reviewed.
- [ ] Final readiness report published.
- [ ] PR remains unmerged until the user explicitly authorizes merge.

This document does not authorize implementation. It defines the evidence required before a separate implementation phase can begin.


## 11. Full MVP scope correction

The initial seven-epic decomposition was incomplete because it did not explicitly represent approved profile, goals, measurements, statistics, calendar, export and deletion requirements. The dependency-aware epic list above supersedes the earlier seven-epic list.

Additional traceability requirements:
- EP-05 must cover R-128–R-140 (goals, proposals, measurements, corrections and voiding).
- EP-06 must cover R-83–R-98 and R-118–R-127 (statistics, dashboards, search and calendar).
- EP-07 must cover R-70–R-82, R-183, R-193–R-200 and R-213–R-215 (notifications, privacy, export/deletion, media and recovery).
- EP-08 must include all Coach/Athlete/dual-capability journeys, not just invitations and execution.
- EP-09 must cover R-60–R-65 and R-163–R-178 (feature activation, migration, test/release strategy).

## 12. Handover completeness rule

Do not mark preparation ready until every requirement R-01–R-233 is classified as:
1. MVP with linked design and test;
2. explicitly deferred/non-goal with approved scope basis; or
3. external gate with accountable owner/evidence.

A requirement may not disappear merely because it is absent from the first schema draft, command catalogue or screen inventory.
