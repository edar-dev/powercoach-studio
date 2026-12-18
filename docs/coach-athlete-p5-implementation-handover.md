# Coach–Athlete — P5 Implementation Handover & Readiness

**Status:** Handover package prepared; bounded identity/mapping RTI review pending  
**Scope:** Preparation outputs and future implementation planning only. No implementation is authorized.

## 1. Purpose

P5 assembles the reviewed product, database/security, backend/integration and Flutter/UX specifications into a traceable package for the Project Owner's planning and Cursor-assisted implementation workflow. The bounded CA-03/CA-04 identity and mapping foundation is READY FOR IMPLEMENTATION; migration and release gates remain separate. It must prevent implementation agents from inventing product behavior, silently weakening security or treating design drafts as executed evidence.

## 2. Required source documents

| Artifact | Purpose | Current status |
|---|---|---|
| `coach-athlete-experience.md` | Product baseline, R-01–R-233, D-01–D-10 | Product refinement complete |
| `coach-athlete-p2-data-dictionary.md` | Field inventory, ownership/sensitivity and DB issue dispositions | Planning baseline; DB-01–DB-26 dispositions recorded; invite-first identity-binding design partially resolved: PD-UX-04/05 approved; physical schema and lock design open |
| `coach-athlete-sql-draft-cross-review.md` | Static schema/RPC cross-review | Findings recorded; no runtime validation |
| `coach-athlete-m0-technical-baseline.md` | Repository/architecture evidence | Complete |
| `coach-athlete-m1-preparation.md` | Migration, Storage, functions, codec and legacy execution inventory | Repository preparation complete |
| `coach-athlete-p2-database-security-design.md` | Data/security design | Planning baseline; identity-binding and physical proof remain open |
| `coach-athlete-p3-backend-integration-design.md` | Backend command/event contracts | Planning baseline; invite-first identity-binding mismatch documented; exact RPC/types and runtime proof pending |
| `coach-athlete-p4-flutter-ux-design.md` | UX and client behavior | Planning baseline; COACH-01 aligned with invite-first; no Flutter implementation |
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

Vertical slicing and exact task ordering are owned by the Project Owner and must be finalized only after P2–P4 contract reconciliation and evidence-gate review.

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
- the Project Owner completes self-review, confirms the bounded slice and records all slice-specific blockers; no separate team acceptance is required.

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


## 13. Preparation-stage implementation task breakdown

The task IDs below are planning identifiers, not GitHub issues, assignments or authorization to implement. They define the minimum vertical slices and evidence expected after a separate implementation approval. Estimates are intentionally omitted until engineering inspects the final P2–P4 contracts and runtime baseline.

| Task | Epic | Scope / deliverable | Depends on | Acceptance evidence | Verification references | Accountable role |
|---|---|---|---|---|---|---|
| CA-01 | EP-01 | Reconcile remote Supabase schema, migration history, grants, RLS, functions and Storage against repository baseline | None; pre-implementation gate | Signed inventory; drift report; no unexplained remote objects | OPS-004 | Backend / platform |
| CA-02 | EP-01 | Establish pinned disposable PostgreSQL/Supabase environment and repeatable reset procedure | CA-01 | Clean environment health evidence; documented versions and reset | MIG-001 | Backend / platform |
| CA-03 | EP-01 | Finalize AthleteProfile identity and account-link invariants | P2 DB-01–DB-05; CA-01 | Approved schema/RPC contract; uniqueness and null-user lifecycle documented | ID-001–ID-003, ID-008–ID-010 | Product + backend |
| CA-04 | EP-01 | Finalize invite-first Customer-to-Athlete mapping lifecycle and pending-invitation identity binding | CA-03; CA-01; PD-UX-01; DB-01–DB-05 | Coach cannot select/search/create/claim AthleteProfile; Pending invitation binds to owned Customer context without mapping/profile FK; no provisional mapping is created; verified acceptance resolves/reuses or creates AthleteProfile and creates mapping atomically; same-normalized-email Pending invitations are invalidated atomically; mapping archive/reactivation/cardinality, active-relationship conflicts and deterministic lock order are specified | ID-004–ID-007, ID-011–ID-015, SEC-002 | Project Owner (single owner) |
| CA-05 | EP-01 | Implement/test capability-aware profile and preference contracts | CA-03; P2 DB-13/DB-23; P3 profile/preferences | Field allowlists, ownership and cross-device/local preference behavior verified | ID-008–ID-010, SEC-004 | Backend + Flutter |
| CA-06 | EP-02 | Implement invitation persistence, token hashing, expiry and idempotent create/resend/revoke | CA-03/04; DB-02–DB-05; D-09 adapter contract | Seven-day server expiry; single-use token; at most one Pending invitation per Coach/Customer context; immutable recipient and normalized-email correlation; delivery separate from business state | INV-001, INV-005, INV-009, NOT-001/002, IDEM-001/002 | Backend |
| CA-07 | EP-02 | Implement atomic verified-email acceptance, profile link and competing-invite invalidation | CA-06; DB concurrency disposition | One Active relationship maximum; all other Pending invitations with the same normalized recipient email are invalidated atomically; different-address invitations are not falsely correlated | INV-002–INV-008, INV-010–INV-011 | Project Owner (single owner) |
| CA-08 | EP-02 | Implement relationship revoke, freeze and archive semantics; Athlete block foundation is delivered in CA-03/04/06/07 | CA-07; D-01; DB-07/08 | Revocation terminal; in-progress executions frozen; former Coach denied; archive changes no permission; existing block history remains effective | INV-012/013, REL-001–REL-005, EXE-019–021, SEC-002/003 | Backend + security |
| CA-09 | EP-02 | Implement notification event routing and in-app inbox for relationship lifecycle | CA-06–08; P3 event contracts; DB-19/26 | Events emitted only after successful operation; recipient and content server-derived; deduplication | NOT-001–NOT-005, OPS-001/002 | Backend |
| CA-10 | EP-03 | Finalize source codec compatibility corpus and loss-detection rules | P1 codec inventory; DB-06/12/24 | Historical fixtures cover current and legacy envelope; lossy/defaulted snapshot rejected or explicitly handled | PUB-003–PUB-005, MIG-003 | Backend + Flutter |
| CA-11 | EP-03 | Implement publication snapshot mapper and completeness validation | CA-10; CA-08; P2 DB-06/12 | Snapshot is complete, immutable and independent of mutable Coach-owned source entities | PUB-001–PUB-005 | Backend |
| CA-12 | EP-03 | Implement publication versioning, validity dates, withdrawal and supersession | CA-11; DB-06/07/09 | Concurrent republish serialized; old execution remains version-bound; new starts blocked as specified | PUB-006–PUB-010 | Backend |
| CA-13 | Deferred future scope | No MVP deliverable; publication media is excluded under PD-UX-03 | Approved scope change | Not applicable to MVP; preserve future private immutable revision constraints only | MED-001–MED-007 (deferred) | Product + platform + security |
| CA-14 | EP-04 | Implement relational execution start/resume and logical-session uniqueness | CA-12; DB-08/09 | Explicit start only; at most one InProgress; stable publication/session binding | EXE-001–EXE-005 | Backend |
| CA-15 | EP-04 | Implement execution exercise/set capture and validation | CA-14; D-02/D-06; P2 execution contract | Completed/Skipped semantics; performed sets only; reps/load/unit/RPE constraints enforced | EXE-006–EXE-014 | Backend + Flutter |
| CA-16 | EP-04 | Implement save, complete, abandon and immutable completed state | CA-15; DB execution invariants | Atomic completion; abandon terminal; retries safe; no direct mutation of completed data | EXE-004–EXE-007, EXE-015, IDEM-001–003 | Backend |
| CA-17 | EP-04 | Implement append-only correction revisions and effective-value projection | CA-16; DB revision disposition | Original and revisions retained; target ownership enforced; statistics consume effective value | EXE-016–EXE-018, STAT-003 | Backend |
| CA-18 | EP-05 | Implement relationship goals and immutable Achieved transition | CA-08; DB-14; P3 goal contract | Goal status transitions explicit; Achieved immutable; former Coach blocked | GOAL-001, GOAL-004/005 | Backend + Flutter |
| CA-19 | EP-05 | Implement Athlete goal proposals and Coach decision history | CA-18 | Proposal separate from agreed goal; accept/reject auditable | GOAL-002/003 | Backend + Flutter |
| CA-20 | EP-05 | Implement measurement events, units, provenance, correction and voiding | CA-08; DB-15; D-05 where retention applies | Append-only revisions; voided data excluded; no inferred units | MEAS-001–MEAS-005 | Backend + Flutter |
| CA-21 | EP-06 | Implement deterministic statistics projections and time-window contracts | CA-16/17/20; DB-17 | Rebuildable calculations; explicit units/boundaries; missing vs zero; statistics failure does not block writes | STAT-001–STAT-006 | Backend |
| CA-22 | EP-06 | Implement Coach/Athlete calendars and personal schedule isolation | CA-12/14; DB-18 | Date-only semantics; no auto-execution; personal schedule not shared or publication-mutating | CAL-001–CAL-004 | Backend + Flutter |
| CA-23 | EP-06 | Implement context-scoped dashboards and search | CA-05/08/12/16/18/20/21/22 | Search and dashboard projections scoped by capability and authorization; stable pagination | SEC-002–004; relevant STAT/CAL cases | Backend + Flutter |
| CA-24 | EP-07 | Implement export job, scoped package and authenticated download | P2 DB-16/25; D-05 | Own-data scope only; lifecycle states; no Coach-private or cross-Athlete data | EXP-001/002 | Backend + platform |
| CA-25 | EP-07 | Implement deletion request orchestration, category disposition and restore reapplication | D-05; DB-16/25 | No unsupported retention promises; deletion decision survives restore; media/cache handled | DEL-001–003, OPS-003 | Backend + privacy/legal + platform |
| CA-26 | EP-07 | Finalize email provider adapter, sender configuration, retry and rate limiting | D-09; CA-06 | Secrets server-side; at-least-once delivery with deduplication; provider failure isolated | NOT-001/002/004, OPS-001/002 | Platform / operations |
| CA-27 | EP-08 | Implement capability-aware navigation and context-scoped route guards | CA-05/08; P4 route review | Deep links reauthorize; workspace switch does not cross-contaminate state | SEC-004, MIG-005 | Flutter + backend |
| CA-28 | EP-08 | Implement Coach mapping, invitation, relationship and publication journeys | CA-04/06–12; P4 UX-02–08 (media excluded) | Screen-level acceptance in P4 met for loading/empty/error/conflict/denied states | ID/INV/REL/PUB/MED catalogue | Flutter |
| CA-29 | EP-08 | Implement Athlete invitation, publication, execution and history journeys | CA-07–17; P4 UX-05/08–12 | Screen-level acceptance in P4 met; no false success on uncertain outcomes | INV/PUB/EXE/IDEM catalogue | Flutter |
| CA-30 | EP-08 | Implement profile, goals, measurements, statistics, calendar, export and deletion journeys | CA-05, CA-18–25; P4 UX-14–21 | Field-level P4 criteria met; units/provenance/privacy and terminal states preserved | ID/GOAL/MEAS/STAT/CAL/EXP/DEL catalogue | Flutter |
| CA-31 | EP-08 | Implement notification, search and dashboard surfaces | CA-09, CA-23; P4 UX-13/22 | Stale resource authorization, deduplication and context isolation verified | NOT-001–005; SEC-002–004 | Flutter + backend |
| CA-32 | EP-09 | Implement feature activation and progressive rollout controls | CA-03–31; DB-20; D-07/D-10 where relevant | Disabled features denied server-side; environment separation; staged activation reversible | MIG-005, OPS-004 | Backend + platform |
| CA-33 | EP-09 | Implement explicit legacy backfill and reconciliation tooling | CA-10/11; DB-20–24 | Idempotent runs; IDs preserved; ambiguous executions remain legacy; per-run audit | MIG-002–004 | Backend + data |
| CA-34 | EP-09 | Execute full legacy regression and Coach workflow compatibility suite | CA-33; repository test baseline | Existing Customer, WorkoutPlan, codec and legacy execution tests pass with evidence | MIG-002/003; existing Flutter regression suites | QA + Flutter |
| CA-35 | EP-09 | Complete security, concurrency, recovery, restore and release evidence | All prior tasks; D-05/D-07/D-09/D-10 gates | Independent-account RLS, concurrency, idempotency, backup restore, observability and release gates accepted | SEC, IDEM, OPS, DEL, MIG plus R-163–R-201 | QA + security + platform + product |

### 13.1 Dependency graph

The critical dependency chain is:

`CA	ext{-}01 ightarrow CA	ext{-}02 ightarrow CA	ext{-}03 ightarrow CA	ext{-}04 ightarrow CA	ext{-}06 ightarrow CA	ext{-}07 ightarrow CA	ext{-}08`

Then the main product verticals proceed:

- Publication MVP: `CA-10 → CA-11 → CA-12`; media task CA-13 is deferred and is not a dependency.
- Execution: `CA-12 → CA-14 → CA-15 → CA-16 → CA-17`
- Goals/measurements: `CA-08 → CA-18 → CA-19`; `CA-08 → CA-20`
- Progress/calendar: `CA-16/17/20 → CA-21`; `CA-12/14 → CA-22`; relevant domains → `CA-23`
- Privacy/communications: `CA-06–09 → CA-24–26`, with CA-25 gated by D-05
- Flutter: backend contracts and P4 closure → `CA-27–31`
- Rollout: all verticals → `CA-32–35`

The graph is a dependency proposal, not a calendar or a promise of parallel execution. Exact sequencing must account for shared schema and migration dependencies.

### 13.2 Cross-cutting gates and accountable roles

| Gate | Accountable role | Evidence required | Current status |
|---|---|---|---|
| P2 DB-01–DB-26 disposition | Backend / database engineering | Consolidated design dispositions in P2 data dictionary §12; technical proof remains | Planning baseline complete; runtime proof pending |
| Remote Supabase parity | Platform / database engineering | Authorized remote inventory and drift reconciliation | Not verified |
| Disposable DB runtime | Platform / database engineering | Pinned local runtime, clean migration replay and health evidence | Not verified |
| Product decisions PD-UX-01–03 and DEC-UX-04–06 | Product owner / privacy reviewer as applicable | Adopted decisions in P4 §§23–24; media deferred | Closed for MVP planning |
| Early requirement re-baseline | Product owner / business analyst | BASE-001–BASE-106 adopted; legacy R-01–R-59 are historical/unrecoverable, not aliases | Closed for planning |
| Requirement-level traceability | Business analyst + QA | R-60–R-233 and BASE rows linked; coarse links are explicitly coverage obligations and require concrete suite mapping at slice planning | Planning baseline complete; detailed slice mapping remains |
| D-05 privacy/deletion | Privacy/legal owner | Approved category retention, legal basis, backup and restore policy | External gate |
| D-07 SLO/recovery | Platform / operations | Numeric SLI/SLO, availability, RPO/RTO and restore evidence | External gate |
| D-09 email | Platform / operations | Provider, sender domain, secrets, rate limits and delivery test | External gate |
| D-10 capacity | Platform / operations | Workload assumptions and capacity validation | External gate |
| Release acceptance | Product owner + QA + security + platform | Explicit sign-off against release gate | Not started |

### 13.3 Task completion semantics

- A task is **design-ready** only when its input contracts and acceptance criteria are approved.
- A task is **implementation-complete** only when code, migrations (if any), automated tests and traceability updates exist.
- A task is **verified** only when its required tests have actually run in the target isolated environment and evidence is recorded.
- A task cannot close by replacing a failed test with a weaker assertion or by marking a test catalogue entry as passed.
- No task in this table is assigned to an individual, estimated, scheduled or authorized by this document.



## 10. P2–P3–P4 reconciliation impact — 2026-12-17

Implementation handover must include the newly explicit CoachProfile aggregate (separate from AthleteProfile and Customer), bounded account/context preferences (no notification preferences), quantitative/descriptive goal validation, measurement type/unit/provenance and trend/comparison rules, measurement revision export, and R-123-constrained personal schedule behavior. New future verification IDs: CPRO-001–004, PREF-001–007, GOAL-006–007, MEAS-006–008, STAT-007–008, EXP-003, CAL-005–006. They are specifications only and remain Not run. The measurement type/unit/precision catalogue and preference sync/local inventory remain design prerequisites; do not infer them during implementation.

## 14. Additional implementation preparation tasks from cross-domain closure

The following tasks extend CA-01–CA-35. They are planning-only and do not authorize implementation.

| Task | Epic | Scope / deliverable | Depends on | Acceptance evidence | Verification references | Accountable role |
|---|---|---|---|---|---|---|
| CA-36 | EP-01 / EP-08 | Finalize CoachProfile, AthleteProfile and preference field allowlists/projections | CA-03/05; DB-13; R-141–R-150 | Separate aggregates, editable fields, privacy projections and account/context synced/local matrix approved | CPRO-001–005; PREF-001–012; NFR-001/002 | Product + backend + Flutter |
| CA-37 | EP-05 | Finalize measurement type/unit/precision and custom-type catalogue | CA-20; DB-15; R-133–R-140 | Explicit type/unit compatibility, precision/range, provenance and same-author correction/void semantics; cross-author mutation denied pending policy | MEAS-001–012; STAT-007/008 | Product + backend + QA |
| CA-38 | EP-06 | Finalize descriptive metric catalogue and query acceptance vectors | CA-17/20/21; DB-17 | Every metric has formula, source timestamp, units, grouping, inclusion/exclusion, missing/zero/void semantics | STAT-001–010 | Backend + data + QA |
| CA-39 | EP-08 | Implement recommended separate Athlete shell and canonical route map | CA-27; P4 §21; route ADR | Coach routes preserved; Athlete invite-first route; capability guards and cache isolation | ROUTE-001–010 | Flutter + backend |
| CA-40 | Deferred future scope | No MVP deliverable. Reopen only through an approved scope change for media capability | Approved scope change | Not applicable to MVP; preserve future design constraints only | MED-001–007 (deferred) | Product + platform + security |
| CA-41 | EP-07 / EP-09 | Finalize deletion category graph and restore reapplication procedure | CA-25; DB-10/16/25; D-05 | Category-by-category action, legal basis/hold, backup/cache/media/export behavior approved | DEL-001–004; OPS-003 | Privacy/legal + backend + platform |
| CA-42 | EP-09 | Produce NFR verification and operational evidence plan | CA-01/02/34/35; R-163–R-201 | NFR-01–13 linked to concrete test level, owner, evidence artifact and environment | NFR-001–013; OPS/SEC/MIG | QA + platform + security |

### 14.1 Requirement-to-task routing for R-60–R-233

| Requirement range | Primary implementation tasks | Verification linkage |
|---|---|---|
| R-60–R-65 | CA-01/02/32/33/34 | REQ-060–065; MIG-001–005; OPS-004 |
| R-66–R-69 | CA-06–17/27–35 | REQ-066–069; IDEM/EXE/SEC; outcome-unknown and concurrency tests |
| R-70–R-75 | CA-09/26 | REQ-070–075; NOT-001–008; OPS-001/002/005 |
| R-76–R-82 | CA-03–05/24/25/36/41 | REQ-076–082; ID/CPRO/SEC/EXP/DEL |
| R-83–R-90 | CA-17/20/21/23/37/38 | REQ-083–090; STAT/MEAS/EXP |
| R-91–R-98 | CA-27–31/39 | REQ-091–098; ROUTE/SEC and UX acceptance |
| R-99–R-106 | CA-10/11/13 | REQ-099–106; PUB/MED and catalog regression |
| R-107–R-117 | CA-10–13 | REQ-107–117; PUB and codec fixtures |
| R-118–R-127 | CA-12/22/39 | REQ-118–127; CAL/ROUTE |
| R-128–R-140 | CA-18–21/37/38 | REQ-128–140; GOAL/MEAS/STAT/EXP |
| R-141–R-150 | CA-05/36 | REQ-141–150; CPRO/PREF |
| R-151–R-162 | CA-27–31/35/39 | REQ-151–162; typed error, retry, cache and route tests |
| R-163–R-178 | CA-02/34/35/42 | REQ-163–178; all test suites |
| R-179–R-190 | CA-21/23/26/35/38/42 | REQ-179–190; performance, observability and capacity evidence |
| R-191–R-201 | CA-01/02/25/33/35/41/42 | REQ-191–201; restore, deletion and recovery tests |
| R-202–R-220 | CA-01–42 as applicable | REQ-202–220; architecture, security and integration contracts |
| R-221–R-223 | No MVP feature task; boundary enforced across all epics | REQ-221–223; billing-independence scope check |
| R-224–R-233 | CA-01–42; final acceptance CA-35 | REQ-224–233; end-to-end and release gate |

## 15. Dependency and estimation-input update

Additional dependency edges:
- CA-36 depends on CA-03/05 and adopted PD-UX-01/02 profile identity/disclosure decisions; final field allowlists remain bounded by approved requirements.
- CA-37 depends on CA-20 and the supported measurement type/unit/precision catalogue.
- CA-38 depends on CA-17/20/21 and the effective-value/revision semantics.
- CA-39 depends on CA-27 and the P4 §21 route recommendation; PD-UX-01 identity behavior is adopted.
- CA-40 is Deferred — future scope; it has no MVP dependencies and must be excluded from MVP planning/estimates/acceptance.
- CA-41 depends on D-05 privacy/legal approval and DB-10/16/25 category disposition.
- CA-42 depends on CA-01/02/34/35 and the approved NFR verification environment.

The dependency graph is updated conceptually: identity/profile resolution (CA-03/04/36) precedes invitation (CA-06/07); publication (CA-10–12) precedes execution; media tasks CA-13/40 are deferred; execution/measurement/statistics (CA-14–21/37/38) precedes progress/dashboard; route implementation (CA-27/39) consumes the approved capability model; privacy workflows (CA-24/25/41) remain D-05 gated; final NFR evidence (CA-42) aggregates CA-01/02/34/35.

Estimation inputs required before engineering estimates are requested:
- affected components and existing-code touchpoints;
- database objects/RPCs/RLS/Storage dependencies;
- client journeys and route surfaces;
- integration/provider dependencies;
- test levels and test-data setup;
- migration/backfill/rollback risk;
- unresolved assumptions and external gates.
No story points, person-days or dates are invented in this preparation package.

### 15.1 Updated readiness gate ownership

| Gate | Owner role | Evidence | Classification |
|---|---|---|---|
| Early requirement baseline | Product owner + BA | BASE-001–BASE-106 adopted; legacy R-01–R-59 recorded as unrecoverable/superseded with no alias mapping | Closed for planning; preserve provenance |
| PD-UX-01 identity | Product owner + privacy + backend | Adopted invite-first reuse-or-create contract in P4 §23 | Closed product decision; technical proof remains in ID-011–015 |
| PD-UX-02 disclosure | Product owner + privacy | Optional configured Coach display name only; generic fallback in P4 §23 | Closed product decision; privacy/legal release review remains D-05 |
| PD-UX-03 media | Product owner | Publication media excluded from MVP | Deferred future scope; not an MVP blocker |
| Remote Supabase parity | Platform/database | Authorized drift inventory | Pre-migration gate |
| Disposable DB runtime | Platform/database | Pinned runtime, clean migration replay and catalog/RLS test evidence | Pre-migration gate |
| D-05 | Privacy/legal | Approved category retention/deletion/backup matrix | Deletion/release gate |
| D-07 / D-10 | Platform/operations | SLO/RPO/RTO and workload/capacity evidence | Production sizing/release gate |
| D-09 | Platform/operations | Provider account/domain/sender/secrets/rate-limit evidence | Invitation email delivery gate |

The engineering team can estimate unaffected work while slice-specific gates are pending, but must not implement an affected slice by assuming the unresolved decision.

## 16. Verification reference reconciliation

The implementation task table must also include the following newly specified cases:
- CA-36: PROF-001/002, CPRO-001–004, PREF-001–010, SEC-002/004.
- CA-37: MEAS-001–012, STAT-007/008.
- CA-38: STAT-001–010.
- CA-39: ROUTE-001–010.
- CA-40: Deferred — future media scope; MED-001–007 and MEDIA-001 are not MVP acceptance obligations.
- CA-41: DEL-001–005, EXP-003/006, OPS-003.
- CA-42: NFR-001–013, OPS-001–005, SEC-001–009, MIG-001–006.

## 17. Early requirement source recovery artifact

Added `docs/coach-athlete-requirement-rebaseline-proposal.md`. It extracts 106 normative statements from Sections 2–9 as proposed BASE-001–BASE-106, with source section and line references. These identifiers are not approved and are not mapped to legacy R-01–R-59. The Product Owner adopted the controlled BASE re-baseline on 2026-12-17. BASE-001–BASE-106 are canonical for this early requirement scope; R-01–R-59 remain historical/unrecoverable and are not aliases. The remaining work is to preserve this crosswalk and its source provenance, not to recover or recreate old IDs.



## 18. Product decision closure and conditional implementation readiness (2026-12-17)

### 18.1 Adopted decisions
The Product Owner explicitly directed the team to proceed using recommended solutions. The following are now the working product baseline and supersede earlier open-gate rows for these decisions:

| Decision | Adopted baseline | MVP impact |
|---|---|---|
| Early requirements | BASE-001–BASE-106 are canonical for the former R-01–R-59 narrative scope; legacy R IDs are historical/unrecoverable, not aliases. | Traceability crosswalk uses BASE IDs. |
| PD-UX-01 identity | Invite-first; reuse AthleteProfile only when already linked to accepting Auth user; otherwise create one atomically. No unlinked-profile claim/search/auto-merge. | Identity/invitation slice has deterministic behavior. |
| PD-UX-02 disclosure | Optional explicitly configured Coach display name only; generic fallback; no other Coach/Customer fields. | Invitation payload and UI can be specified. |
| PD-UX-03 media | Publication media deferred entirely from MVP. | Remove media upload/Storage/signed-URL tasks from MVP; future scope only. |

### 18.2 MVP exclusions and task disposition
- CA-13 and CA-40 are removed from the MVP critical path and retained as **Deferred — future media capability**. No media upload, media storage policy, media resolution or media UI is delivered in MVP.
- The existing user-backup Storage feature is unaffected.
- CA-04/CA-36 must implement the adopted invite-first profile resolution and minimal identity projection; no profile discovery/claim UI is required.
- Verification catalogue must add the acceptance cases listed in §23 P4 and P3 §20; media-specific tests are deferred with the media scope, except existing unrelated Storage regression tests.

### 18.3 Gate classification

| Gate | Classification | Must be satisfied when |
|---|---|---|
| BASE crosswalk and D-01–D-03 reconciliation | Pre-implementation documentation gate | Before implementation plan is baselined; individual uncovered statement remains a task-level acceptance gap. |
| P2/P3/P4 adopted decision reconciliation | Pre-implementation documentation gate | Before engineering handover. |
| Engineering team handover acceptance and estimates | Planning/ownership gate | Before sprint commitment; estimates are produced by engineering, not invented here. |
| Remote Supabase parity inventory | Pre-migration gate | Before designing/finalizing executable migrations against remote state. |
| Disposable PostgreSQL/Supabase runtime + replay/RLS/concurrency evidence | Pre-migration/technical validation gate | Before any migration is considered deployable; must be performed by Platform/Database Engineering. |
| D-05 legal/privacy retention/deletion approval | Production release gate; blocks deletion/retention-sensitive activation | Before enabling deletion/retention workflows or production release. Build may proceed behind disabled capability only if no unapproved retention behavior is activated. |
| D-07 numeric SLO/RPO/RTO | Production operations gate | Before production launch and operational commitment. |
| D-09 provider/account/domain/sender | Invitation email delivery gate | Before production invitation email is enabled; local/integration adapter contract can be built independently. |
| D-10 workload/capacity sizing | Production sizing gate | Before production rollout; update from pilot telemetry. |
| Media | Deferred product scope | Reopen only through approved change request. |

### 18.4 Conditional readiness decision

**Preparation package status: READY FOR IMPLEMENTATION PLANNING, CONDITIONAL ON THE PRE-IMPLEMENTATION CHECKLIST BELOW.** This is not release readiness and does not mean SQL/RLS/migrations have been validated.

The implementation work may be decomposed and estimated against the adopted baseline. Work affecting remote migration, deletion/retention activation, production email delivery, SLO commitments or media must remain gated as classified above. Platform/Database Engineering must own remote parity and disposable runtime validation; the Product Owner is not expected to run local database infrastructure.

### 18.5 Pre-implementation checklist

- [x] BASE-001–BASE-106 crosswalk has explicit row-level design, verification and task references; static validation confirms 106 unique IDs and complete range coverage.
- [x] D-01–D-03 references reconciled to canonical decision sections and BASE/narrative provenance without fabricated legacy aliases.
- [x] P2 DB-01–DB-26 have design dispositions and evidence requirements; remaining items are technical validation, not unresolved product semantics.
- [x] P3 command/query, error, event/outbox and lock-order contracts reconciled with P2.
- [ ] P4 PD-UX-01–UX-24 acceptance criteria reconcile with adopted PD-UX-01/02 and media exclusion.
- [x] Verification catalogue includes profile create/reuse, duplicate/concurrent acceptance, mismatched email and disclosure minimization cases; all remain Not run.
- [x] CA-01–CA-42 dependencies updated; CA-13/CA-40 are deferred and removed from MVP dependencies.
- [ ] Engineering team accepts handover and supplies estimates/owners before sprint commitment.

The documentation/package checks are complete as recorded in §18.7. Engineering acceptance and estimates require engineering participation and cannot be asserted by the BA.


### 18.6 Task table correction
CA-28 no longer depends on CA-13. CA-13 and CA-40 remain in the catalogue for future media scope only and must be excluded from MVP sprint planning, estimates and acceptance. No publication media dependency may block the no-media MVP publication flow.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.


### 18.7 Final documentation QA evidence

- BASE inventory: 106/106 unique canonical IDs present; 106 row-level traceability entries link each statement to design, verification suites and implementation workstream.
- R-60–R-233: 174/174 unique requirement rows remain present.
- Verification catalogue: 384 table rows; no duplicate test identifiers after the identity/disclosure additions.
- D-01–D-03: crosswalk added to canonical decision sections and verification/workstream references; no old R-ID alias is fabricated.
- UX decision identifiers: product gates use PD-UX-01–PD-UX-08, distinct from P4 screen IDs UX-01–UX-24.
- Media scope: CA-13/CA-40 are future-scope; CA-28 no longer depends on CA-13.
- Verification status: test cases are designed only; none is represented as executed or passed.

The remaining handover action is engineering-team acceptance, assignment and estimation before sprint commitment. This cannot be completed by documentation authoring alone.

## 19. Historical handover reconciliation — superseded by §20

### Closed for implementation planning
- Product decisions: BASE-001–BASE-106 adopted; R-01–R-59 retained as historical/unrecoverable, with no fabricated aliases.
- PD-UX-01: invite-first identity, reuse only a profile linked to the accepting Auth user, otherwise atomic profile creation; no unlinked-profile discovery/claim/auto-merge.
- PD-UX-02: optional explicitly configured Coach display name only; generic fallback; no Auth email, phone, bio, avatar, website, subscription or Customer data in invitation projection.
- PD-UX-03: publication media excluded from MVP; CA-13/CA-40 and media-specific tests are deferred, not blockers.
- P4: UX-01–UX-24 acceptance outcomes reconciled in P4 §24; P4 is design-complete for implementation planning.
- P2/P3: design dispositions and conservative boundaries consolidated in P2 data dictionary §12, P2 security design §21 and P3 §22.
- Verification: REQ/NFR rows are traceability obligations; domain suites are concrete test design units; none has been executed.

### Remaining handover conditions
| Condition | Owner | Required evidence | Blocks |
|---|---|---|---|
| Engineering acceptance, accountable implementers and estimates | Engineering Lead / workstream leads | Accepted handover, named owners, estimates and sequencing | Sprint commitment |
| Physical schema/RPC finalization and DB-01–DB-26 implementation proof | Platform/Database + Backend | Reviewed physical design, PostgreSQL-valid constraints, RLS/grants, migration replay and independent-account/concurrency evidence | Executable migration / DB slice |
| Supabase remote parity | Platform/Database | Authorized schema/migration/grant/RLS/function/Storage inventory and drift report | Migration finalization |
| Disposable PostgreSQL/Supabase runtime | Platform/Database | Pinned runtime, clean replay, catalog/grant/RLS/RPC evidence | Migration deployability |
| D-05 privacy/legal | Privacy/Legal | Approved retention/deletion/legal-hold/backup category matrix | Deletion activation and production release |
| D-07 SLO/recovery | Platform/Operations | Numeric SLO, availability, RPO/RTO and restore evidence | Production commitment |
| D-09 email | Platform/Operations | Provider/account/domain/sender/secrets/rate limits and delivery test | Production invitation email |
| D-10 capacity | Platform/Operations | Workload assumptions and capacity evidence | Production rollout |

Engineering may estimate and sequence unaffected work while external gates are pending. It must not implement an affected slice by guessing a missing policy or claiming a gate passed.

### Corrected MVP task boundary
- CA-13 and CA-40 are Deferred — future media scope; remove them from MVP estimates, critical path and acceptance.
- CA-28 has no dependency on CA-13.
- CA-36 resolves CoachProfile/AthleteProfile/preferences using approved field allowlists; candidate local fields are not implicitly approved.
- CA-37 carries the supported measurement type/unit/precision catalogue as an explicit design input; unsupported values fail closed.
- CA-38 carries deterministic metric formulas, source timestamps, units, missing/zero/void semantics and query vectors.
- CA-41 remains D-05 gated for deletion category activation.
- CA-42 maps each NFR to a concrete verification level, owner, environment and evidence artifact; numeric operational targets are not invented.

### Handover decision
**Preparation package: READY FOR IMPLEMENTATION PLANNING.** It is not a declaration of unconditional implementation authorization, sprint commitment, migration readiness or release readiness. Engineering acceptance and estimates remain human/team-owned. The repository work in this PR remains documentation-only.


## 20. Single-owner execution and self-review model (2026-12-18)

This section is authoritative and supersedes earlier handover references to engineering-team acceptance, Engineering Lead/workstream ownership, named implementers or team-produced estimates.

### 20.1 Accountability
The Project Owner is the sole human contributor and holds Product Owner, Engineering Owner and implementer accountability. The Project Owner owns task selection, estimates, sequencing, implementation, verification and final acceptance. Cursor is an execution assistant; generated plans and changes require owner review.

No separate Engineering Lead, backend, Flutter, QA, Platform or workstream owner is assumed. The role categories retained in older task/dependency tables are skill/domain classifications, not assignments to other people.

### 20.2 Owner-controlled planning
Before starting a bounded implementation slice, the Project Owner:
- reviews the current PR diff and confirms that approved BASE and PD-UX decisions are preserved;
- selects tasks from CA-01–CA-42 in dependency order, excluding deferred CA-13/CA-40 from MVP and retaining CA-28's independence from CA-13;
- estimates effort from repository touchpoints, data/RPC/RLS changes, client journeys, integrations, test setup and migration/rollback risk;
- records assumptions, uncertainty, blockers and out-of-scope behavior;
- confirms each task has linked requirements, design references, test IDs, acceptance criteria and stop conditions;
- performs code/design review and records verification evidence before accepting the result.

No numerical estimate is supplied here because it must be grounded in inspection of the selected implementation slice.

### 20.3 Separate readiness gates
| Readiness | Owner | Required evidence |
|---|---|---|
| Implementation planning | Project Owner | Baseline, traceability, design contracts and dependency graph |
| Implementation of a bounded slice | Project Owner | Completed self-review; unambiguous requirements; task AC; resolved dependencies or explicit slice-local gates |
| Migration | Project Owner | Remote Supabase inventory, pinned disposable runtime, clean replay, PostgreSQL/catalog/grant/RLS/RPC and concurrency evidence |
| Release | Project Owner | Applicable test evidence, privacy/legal policy, SLO/recovery targets, email-provider readiness, capacity and rollout/rollback plan |

D-05, D-07, D-09 and D-10 remain evidence-dependent gates. If authoritative policy, provider access, environment access or measured workload evidence is unavailable, the affected behavior remains disabled or the task remains blocked. Do not invent values or mark a gate passed.

### 20.4 Verification and Cursor handover
Every Cursor task must identify: requirement/decision IDs, source documents and sections, scope and non-goals, affected components, acceptance criteria, verification IDs, dependencies, expected evidence and explicit stop conditions. Cursor must not expand scope, decide unresolved product policy, modify remote Supabase, create/deploy migrations or claim tests passed without execution evidence.

Test catalogue entries remain **Designed — not run** until execution artifacts exist. Static document checks are not runtime proof.

### 20.5 Current handover decision
**READY FOR IMPLEMENTATION PLANNING — SINGLE-OWNER MODEL.** The handover is prepared for owner self-review and task-level estimation. It does not authorize all implementation, migration deployment or production release. A bounded slice may move to READY FOR IMPLEMENTATION after owner review and closure of its slice-specific requirements and dependencies. READY FOR MIGRATION and READY FOR RELEASE remain separate evidence gates.


## 21. First-slice preparation reference

The current first-slice candidate is **Identity and explicit Customer mapping foundation (CA-01–CA-04)**. Its scope, dependency order, acceptance evidence, open design contract and blocked status are documented in [coach-athlete-first-slice-preparation.md](coach-athlete-first-slice-preparation.md).

CA-01/CA-02 are evidence gates; CA-03/CA-04 are design-finalization tasks. PD-UX-04 same-normalized-email competition and PD-UX-05 acceptance-time mapping creation are approved. Pending-invitation physical persistence, mapping archive/reactivation/cardinality, active-relationship conflict behavior, lock order and required environment evidence remain open. This is not an implementation authorization.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.

**Implementation acceptance evidence required:** Test both Customer deletion and ownership transfer after invitation creation but before acceptance. In each case assert `Invalidated`, no AthleteProfile creation/link, no mapping, no relationship, and no partial audit/outbox intent inconsistent with the committed outcome.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.

**Required evidence:** Test an existing Active relationship and assert attempted acceptance is rejected, all same-normalized-email Pending invitations (including the attempted one) become `Invalidated`, the existing relationship is unchanged, and no new profile link, mapping, relationship or partial side effect is committed. Include concurrent acceptance attempts.



## 14. CA-03/CA-04 implementation handover — finalized logical contract

Before implementation, Cursor and the Project Owner must use **docs/coach-athlete-ca03-ca04-implementation-contract.md** as the normative contract. CA-03/CA-04 logical design is complete: identity anchoring, Pending invitation persistence, mapping lifecycle/cardinality, acceptance transaction, PD-UX-06/07 outcomes, global lock order, idempotency, privacy and verification cases are specified.

CA-01 remote inventory and CA-02 pinned disposable runtime remain prerequisites for final DDL and executable migrations. Cursor must first inspect Customer deletion semantics and actual migration dependencies, reconcile the local and remote schema evidence, then propose DDL/RPC/RLS/grants and tests for Project Owner review. Do not implement or mutate remote Supabase as part of this preparation handover.


## Historical addendum — CA-03/CA-04 implementation handover — finalized logical contract

Before implementation, Cursor and the Project Owner must use **docs/coach-athlete-ca03-ca04-implementation-contract.md** as the normative contract. CA-03/CA-04 logical design is complete: identity anchoring, Pending invitation persistence, mapping lifecycle/cardinality, acceptance transaction, PD-UX-06/07 outcomes, global lock order, idempotency, privacy and verification cases are specified.

CA-01 remote inventory and CA-02 pinned disposable runtime remain prerequisites for final DDL and executable migrations. Cursor must first inspect Customer deletion semantics and actual migration dependencies, reconcile local and remote schema evidence, then propose DDL/RPC/RLS/grants and tests for Project Owner review. Do not implement or mutate remote Supabase as part of this preparation handover.

## 22. First-slice readiness reconciliation — 2026-12-18

This section supersedes the older first-slice open-design wording in §21 and earlier CA-03/CA-04 handover notes where they conflict with the current authoritative contract and CA-01/CA-02 evidence records.

### Closed preparation items
- PD-UX-01–PD-UX-08 are approved and incorporated into `docs/coach-athlete-ca03-ca04-implementation-contract.md`.
- CA-03/CA-04 logical identity, invite-first persistence, Customer validation, mapping lifecycle/cardinality, relationship conflict, transaction order, idempotency, privacy and verification contract is complete.
- CA-01 remote inventory is documented. The `access_waitlist` missing ledger row is accepted as a historical exception; no repair or replay is permitted.
- Repository evidence confirms the current inspected Flutter persistence path uses `coach_entities`; normalized tables are preserved and remain outside the first-slice write scope.
- CA-02 test/runtime contract is complete and handed over. Execution is Not run / Blocked because the project has no Docker-capable checkout environment or disposable hosted target.

### Bounded first-slice scope
**Identity and explicit Customer mapping foundation (CA-03/CA-04 logical scope):**
- AthleteProfile identity shell linked only by authenticated Auth user ID.
- Customer context resolved from the Coach-owned `coach_entities` record.
- Pending invitation without AthleteProfile or mapping FK.
- Mapping created/reactivated only during verified acceptance.
- Active relationship cardinality and PD-UX-06/07 committed outcomes.
- Narrow server-side RPC, RLS/grants and transaction/idempotency behavior as specified by the normative contract.

Explicit exclusions: profile personal attributes and CoachProfile field persistence; normalized legacy tables; media; goals/measurements/calendar/export/deletion; production email-provider activation; all unrelated Coach Flutter behavior.

### RTI assessment
| Readiness level | Status | Reason |
|---|---|---|
| Product/requirements ready | Ready | PD-UX-01–08 approved; no unresolved first-slice product behavior |
| Logical design ready | Ready | CA-03/CA-04 contract complete |
| Implementation planning ready | Ready | Bounded scope, dependencies, acceptance cases and Cursor handover exist |
| Physical database implementation ready | Blocked | DDL/RPC/grants still require physical design and CA-02/Auth validation |
| Migration ready | Blocked | No clean replay or PostgreSQL/RLS/concurrency evidence |
| Release ready | Blocked | Runtime plus applicable D-05/D-07/D-09/D-10 and security gates remain |

**Decision:** The first slice is ready for implementation design and task breakdown, but is **not yet RTI for database implementation**. Do not mark the overall Coach–Athlete package RTI by treating unavailable runtime evidence as passed. This is a preparation status, not authorization to begin implementation or modify Supabase.

### Physical-design artifact

The first-slice physical design proposal is **`docs/coach-athlete-ca03-ca04-physical-design-proposal.md`**. It is a non-executable design handover, not an approved migration. Cursor/implementation planning must reconcile it with the normative CA-03/CA-04 contract and close PHY-01–PHY-08 before executable DDL. CA-02 runtime and Auth canonicalization evidence remain mandatory before migration acceptance/deployment.

## 23. CA-02 GitHub Actions execution route — 2026-12-18

The earlier CA-02 handover assumed a local Docker host or a disposable hosted Supabase project. Repository inspection and current official documentation establish a third route: use the existing GitHub Actions platform with an ephemeral `ubuntu-latest` runner and a local-only Supabase stack.

- No local Docker installation is required on the Project Owner's machine.
- No hosted Supabase project/branch or production secret is required.
- GitHub Actions is already enabled and used by the repository's Flutter CI.
- The dedicated database workflow, CLI pin, pgTAP/catalog/RLS tests and independent-session concurrency harness have **not** been created or run.

This makes CA-02 execution feasible within the existing platform, but does not produce runtime evidence by itself. A separate implementation phase must create and execute the workflow before migrations can be accepted or deployed. The exact workflow contract and safety guards are in CA-02 §15.

## 24. Bounded identity/mapping RTI package — 2026-12-18

This section supersedes the earlier first-slice readiness descriptions in §§21 and prior CA-03/CA-04 handover notes where they conflict with the current package.

The bounded **Identity, invite-first Customer mapping and invitation acceptance foundation** now has a consolidated implementation specification in **`docs/coach-athlete-ca03-ca04-rti-implementation-package.md`**. The physical design dispositions are recorded in **`docs/coach-athlete-ca03-ca04-physical-design-proposal.md` §11**.

The package defines:
- physical table/column/key/constraint targets and composite relationship integrity;
- Auth deletion fail-closed behavior, current verified-email source and Customer row-lock semantics;
- advisory-lock derivation and deterministic global lock order;
- invitation lifecycle truth table and exact RPC inputs/outputs/typed outcomes;
- transactional audit/idempotency/outbox contract, including encrypted delivery-token handling;
- least-privilege RLS/grants/function-owner model;
- migration sequence, RTI-01–RTI-10 task breakdown, acceptance criteria and Cursor execution instructions.

### Scope boundary

The package includes CA-03/CA-04 and the identity-dependent invitation work CA-06/CA-07, including the PD-UX-08 Athlete block-history foundation and block command. It excludes relationship revoke/freeze/archive behavior (CA-08), in-app notification routing (CA-09), email-provider provisioning/production delivery (CA-26), deletion workflows and all downstream product domains. CA-13/CA-40 remain deferred. Invitation activation requires the block table, shared block-pair lock and checks to be implemented and verified.

### Gate disposition

- CA-01 is closed for this bounded slice by the Project Owner's accepted `access_waitlist` historical exception. No repair or replay is permitted.
- Unknown provenance/consumers of normalized legacy Coach tables remain a separate investigation. This slice must not touch those tables.
- CA-02 runtime design and GitHub-hosted execution route are documented; the workflow and test harness have not been implemented or executed. Runtime, Auth, Vault/pgcrypto, RLS/grants and independent-session concurrency evidence remain mandatory before database-change acceptance/deployment.
- D-05/D-07/D-09/D-10 remain gates for their affected deletion, operations, email and rollout capabilities; they are not blanket blockers for unrelated work in this bounded slice.
- PD-UX-08 is adopted: mapped blocked recipients are rejected before invitation creation/delivery; unmapped recipients may receive a Pending invitation without email-based profile lookup; verified acceptance checks the block and invalidates the same-email Pending group before any mapping/relationship write.
- The Project Owner's self-review and acceptance of the physical choices remain pending. No estimate is fabricated.

**Readiness:** Implementation package prepared for final Project Owner review. The only remaining readiness action is owner acceptance of the physical target and checklist in RTI package §13; CA-02 runtime evidence remains a later database-change gate. READY FOR MIGRATION and READY FOR RELEASE remain separate evidence gates. This update authorizes no implementation, migration, CI workflow, test execution or remote Supabase mutation.


## 24. Project Owner approval — physical design and RTI task plan — 2026-12-18

The Project Owner approved the physical design target in RTI package §§3–10 and the RTI-01–RTI-10 task plan.

This accepts the bounded technical design and implementation handover, including PD-UX-08 block persistence and enforcement. It does not record completion of the full PR-diff self-review or task estimates derived from actual repository touchpoints; both remain owner-controlled outstanding steps. Do not mark the slice READY FOR IMPLEMENTATION until they are recorded. Migration and release readiness remain separate evidence gates. No implementation or database mutation is authorized by this approval.


## 25. Bounded slice readiness and initial estimates — 2026-12-18

The Project Owner confirmed the full PR #347 diff review is complete and acceptable. Physical design §§3–10 and RTI-01–RTI-10 were previously approved. Initial task estimates, their repository evidence and assumptions are recorded in RTI package §11.1.

**Bounded CA-03/CA-04 identity and mapping foundation: READY FOR IMPLEMENTATION.** This is a bounded implementation handover status, not migration readiness or release readiness. RTI-01 is the first execution task and must confirm the complete Customer CRUD/delete consumer surface, particularly the difference between the currently inspected Flutter soft-delete path and the SQL-level authenticated DELETE grant. CA-02 runtime/Auth/Vault/RLS/concurrency evidence remains mandatory before database-change acceptance/deployment. No implementation or database mutation was performed by this documentation update.
