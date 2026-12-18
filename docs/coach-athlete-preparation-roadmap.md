# Coach–Athlete — Preparation Roadmap

**Status:** Bounded CA-03/CA-04 identity and mapping foundation READY FOR IMPLEMENTATION; overall product, migration and release readiness remain bounded by their separate gates  
**Scope:** Product and technical preparation only. No application implementation is authorized by this roadmap.  
**Repository baseline:** `feature/coach-athlete-schema-draft`  
**Related PR:** #347 (Draft)  
**Last updated:** 2026-12-18

## 1. Purpose

This roadmap coordinates the work required to make Coach–Athlete ready for a separate implementation effort. Its output is a reviewed, internally consistent specification package that engineers can use to estimate, plan and implement the capability without making undocumented product decisions.

This is not an implementation plan. Creating executable migrations, changing Flutter/Dart code, deploying Supabase objects, configuring providers, modifying production data, or releasing functionality is outside this preparation scope.

## 2. Phase model and status

| Phase | Name | Status | Exit artifact |
|---|---|---|---|
| P0 | Product Discovery & Requirements | Complete | `coach-athlete-experience.md`, requirements R-01–R-233, decisions D-01–D-10 |
| P1 | Technical Baseline & Repository Analysis | Complete | `coach-athlete-m0-technical-baseline.md`, `coach-athlete-m1-preparation.md` |
| P2 | Database & Security Design | Planning baseline consolidated; identity binding blocker open | DB-01–DB-26 dispositions consolidated; SQL draft not executable and incompatible with invite-first identity until corrected |
| P3 | Backend & Integration Design | Contract baseline consolidated; identity binding blocker open | Command/query/event contracts consolidated; pending invitation persistence and acceptance-time mapping must be reconciled |
| P4 | Flutter & UX Design | Planning baseline consolidated; COACH-01 corrected | UX-01–UX-24 and route/state contracts; no profile discovery in invite-first onboarding |
| P5 | Implementation Handover & Readiness | Planning package prepared; first slice blocked | Single-owner backlog and self-review model; CA-01–CA-04 sequence defined |

P0 and P1 are considered complete based on the existing project artifacts. Their decisions are not reopened unless a documented contradiction is discovered.

## 3. Global rules

1. Approved product requirements and decisions are authoritative. Technical documents must not silently change them.
2. Every proposed technical behavior must be labelled as one of: repository evidence, approved requirement, design proposal, assumption, or open decision.
3. No new product behavior is approved merely because it appears in a technical proposal.
4. Existing `public.coach_entities` remains private and owner-scoped. The Coach–Athlete domain uses separate relational entities.
5. The current Coach Customer remains distinct from the global AthleteProfile. Linking is explicit; never infer identity from matching email.
6. No historical execution facts may be fabricated from legacy defaults or incomplete data.
7. No executable migration, application code, deployed function, Storage bucket, production configuration or data mutation is part of P0–P5.
8. External gates (privacy/legal, provider provisioning, numeric SLO/RPO/RTO and workload sizing) must remain visible and cannot be marked complete by documentation alone.
9. GitHub documentation is the source of truth. Keep the work on the existing Draft PR unless a separate repository decision is made.
10. Cursor handover must distinguish product requirements from implementation choices and list all assumptions that require engineering validation.

## 4. P2 — Database & Security Design

**Objective:** Convert the current schema and security review drafts into a coherent, implementation-ready design specification.

### Work packages
- Validate entity boundaries, ownership, cardinalities and lifecycle state storage against R-01–R-233 and D-01–D-10.
- Review primary/foreign/composite keys, partial unique indexes, check constraints, deletion semantics and concurrency coordination.
- Review invitation and relationship transitions, including expiry, competing acceptance, revocation and blocking.
- Review publication versioning, immutable snapshot references, media revision references and historical access.
- Review execution aggregate, performed-set semantics, revisions, freeze behavior and aggregation.
- Define table-by-table access matrix: anonymous, Coach, linked Athlete, unrelated authenticated user and worker.
- Specify RLS intent, grants, RPC-only mutation boundary and SECURITY DEFINER review requirements.
- Identify schema constraints that cannot be expressed with ordinary FK/CHECK constraints and assign them to RPC/trigger invariants.
- Record design defects, unresolved assumptions and decisions requiring product/legal/operations ownership.

### Deliverables
- Reviewed data dictionary and relationship model.
- Table/column inventory with ownership and sensitivity classification.
- Constraint/index catalogue and lifecycle invariants.
- Authorization matrix and RLS policy intent.
- RPC command catalogue with transaction and locking requirements.
- Database test scenarios, including negative and concurrency cases.
- Design issue register with severity and resolution status.

### Exit criteria
- Every table and relationship maps to an approved requirement or a documented technical need.
- Every state transition has an authoritative actor, preconditions, atomic effects and failure result.
- Every sensitive table has a defined access matrix and default-deny policy intent.
- Every concurrency invariant has a named lock/constraint/idempotency strategy.
- All material schema ambiguities are resolved or explicitly carried as implementation blockers.
- No SQL execution or migration application is claimed.

## 5. P3 — Backend & Integration Design

**Objective:** Specify server-side behavior and integration boundaries independently of Flutter presentation.

### Work packages
- Define domain commands and query contracts for identity/profile, mapping, invitations, relationships, publication, execution, goals, measurements, statistics, calendar, notifications, export and deletion.
- Define request/response envelopes, identifiers, pagination, idempotency, optimistic concurrency and typed error codes.
- Define transaction boundaries and ordering for all multi-aggregate commands.
- Define email delivery and in-app notification event contracts, outbox ownership, retries, deduplication and operational visibility.
- Define private media authorization, immutable object revision reference, signed URL lifecycle and failure behavior.
- Define server-side worker responsibilities and service-role boundary.
- Define audit event taxonomy and privacy-safe logging.
- Define compatibility boundary with existing Customer, WorkoutPlan and legacy session execution flows.
- Identify external provider and environment configuration without selecting vendors absent an approved decision.

### Deliverables
- Backend domain/API contract.
- Command/query catalogue and sequence diagrams.
- Error and conflict catalogue.
- Outbox/event and worker contract.
- Email and media integration contract.
- Audit/observability specification.
- Legacy compatibility and migration-readiness requirements.

### Exit criteria
- Every UI-relevant operation has a defined server contract and authorization rule.
- Mutating commands specify idempotency, transaction scope and concurrency behavior.
- External side effects are outside database transactions and have retry/deduplication behavior.
- No service-role credential or privileged operation is assigned to the Flutter client.
- Provider-specific configuration remains an explicit deployment dependency.

## 6. P4 — Flutter & UX Design

**Objective:** Specify the Coach and Athlete experience, including dual-capability accounts and all non-happy-path states.

### Work packages
- Define capability-aware navigation for accounts that can act as Coach and Athlete.
- Define Coach flows: Customer mapping, invitations, relationships, publication, execution review, goals, measurements, statistics, calendar, dashboards and search.
- Define Athlete flows: profile, invitation inbox, publications, execution, correction history, goals/proposals, measurements, statistics, personal calendar, export and deletion requests.
- Define screen inventory, information architecture, entry points and back-navigation behavior.
- Define loading, empty, offline, expired, revoked, withdrawn, superseded, conflict, permission-denied and retry states.
- Define form validation and mapping of backend errors to actionable UI messages.
- Define accessibility, responsive behavior and localization requirements.
- Define client repository/service responsibilities and local cache boundaries without designing a new offline-write mechanism.
- Define analytics events only where they are justified and privacy-compatible; do not assume tracking without a product decision.

### Deliverables
- Role/capability navigation model.
- End-to-end user journey diagrams.
- Screen specifications and state matrices.
- Field-level validation and error mapping.
- UX acceptance criteria linked to requirement IDs.
- Flutter integration boundary specification.

### Exit criteria
- Every approved user story has a complete journey and all relevant states.
- Dual-capability accounts have unambiguous navigation and actor context.
- UI behavior matches server authorization and lifecycle rules.
- Offline behavior is explicit and does not imply unsupported writes.
- No screen or interaction is treated as approved merely because it appears in a mockup.

## 7. P5 — Implementation Handover & Readiness

**Objective:** Assemble a complete, traceable package for a separate engineering implementation phase.

### Work packages
- Reconcile product, database, backend and UX documents.
- Build requirement-to-design-to-test traceability.
- Split implementation work into dependency-aware epics and vertical slices.
- Define acceptance tests, database/RLS tests, API tests, Flutter tests, end-to-end tests and regression coverage.
- Define implementation sequencing and technical decision gates.
- Record external dependencies, owners and evidence required for closure.
- Define migration rehearsal, rollback/forward-repair, privacy, operational and rollout readiness requirements.
- Produce Cursor-oriented instructions that prohibit unsupported assumptions and scope expansion.
- Run a final consistency and completeness review.

### Deliverables
- Implementation backlog with dependencies and acceptance criteria.
- Test strategy and requirement traceability matrix.
- Detailed verification catalogue and Cursor handover prompt.
- Risk, assumption, issue and dependency registers.
- Implementation sequence and engineering decision log.
- Cursor handover brief.
- Final preparation-readiness report (`coach-athlete-preparation-status.md`).

### Exit criteria
- Every requirement R-01–R-233 is classified and linked to a design element and at least one verification method, or explicitly marked deferred/non-goal/external gate.
- No unresolved product decision is hidden in implementation tasks.
- External gates are named with owners/evidence; release blockers are explicit.
- Engineering can estimate the work without inventing domain behavior.
- The package clearly states what is not authorized until implementation is separately started.

## 8. Cross-phase controls

### Status vocabulary
- **Complete:** artifact exists and its phase exit criteria have been reviewed.
- **In progress:** work is actively being documented/reviewed.
- **Blocked:** required evidence or external decision is unavailable.
- **Deferred:** intentionally excluded from current scope.
- **Not started:** no substantive phase work completed.

### Evidence rules
Repository inspection proves only what is present in the inspected branch. It does not prove remote Supabase parity, runtime behavior, provider configuration, production security or successful tests. Design documentation is not implementation evidence.

### Change control
A contradiction with an approved requirement must be recorded with affected requirement IDs, impact and proposed resolution. Product changes require an explicit product decision. Technical recommendations may be adopted only when they preserve approved behavior and are clearly marked.

## 9. Current external dependencies

| Dependency | Current status | Impact |
|---|---|---|
| Remote Supabase schema/migration/function parity | Not verified | Implementation validation gate; does not prevent design work |
| Disposable PostgreSQL/Supabase runtime | Not verified | Prevents claiming executable database validation |
| Privacy/legal retention and deletion approval (D-05) | External approval required | Production/release gate |
| Numeric SLO, availability, RPO/RTO (D-07) | Requires workload and infrastructure evidence | Operational readiness gate |
| Email provider/account/sender configuration (D-09) | Vendor-neutral contract only | Production email delivery gate |
| Workload and capacity assumptions (D-10) | Requires rollout estimates/pilot telemetry | Infrastructure sizing gate |

## 10. Latest preparation review

The static SQL draft cross-review is recorded in `docs/coach-athlete-sql-draft-cross-review.md` and linked from the readiness report. It confirms that the current SQL proposal is a partial relational foundation and identifies missing concrete schema contracts across several approved MVP domains. P2 remains In progress; this review does not close DB-01–DB-26 or authorize executable migrations.

## 11. Definition of preparation complete

Preparation is complete only when P0–P5 exit criteria are met and the handover package has:
- approved product baseline;
- coherent database/security design;
- complete backend/integration contracts;
- complete Coach/Athlete UX specification;
- traceability and verifiable acceptance criteria;
- implementation backlog and sequencing;
- explicit assumptions, risks and external dependencies;
- a final readiness assessment with no hidden product decisions.

**Preparation completion does not mean the feature is implemented, tested in a live Supabase environment, approved for production or released.**


## 12. Progress update — 2026-12-17

P4 now covers UX-01–UX-24 with field-level contracts, edge states, route/shell recommendation and settings compatibility. DEC-UX-04/05 and UX-06 are design-resolved; UX-01–UX-03 remain explicit product/privacy/media gates.

P5 now includes:
- 42 task-level planning items (CA-01–CA-42);
- dependency chain across identity, relationship, publication, execution, goals/measurements, statistics/calendar, privacy/integrations, Flutter and rollout;
- acceptance evidence and verification references;
- accountable role categories without assigning individuals or inventing estimates.

The traceability register now has one row per R-01–R-233. R-01–R-59 remain GAP because the current product baseline does not provide a defensible individual ID-to-statement mapping for those early requirements. R-60–R-233 have individual source rows but only coarse domain/test references at this stage. NFR-01–NFR-13 remain a separate traceability obligation.

The remaining preparation work is therefore: obtain original R-01–R-59 source or approve the controlled BASE re-baseline; close UX-01–UX-03; complete measurement/profile/media catalogues and remaining P2/P3 counterparts; verify remote Supabase parity and disposable DB runtime; then complete final cross-document/PR review.

No implementation is authorized. P0/P1 remain complete for their documented scope; P2–P5 remain In progress. Remote database parity and runtime validation remain unverified external gates.


## 13. P2/P4 review progress — 2026-12-17

P2 DB-01–DB-12 now have evidence-based proposed dispositions and explicit closure evidence in the P2 design document. Key draft corrections identified: enforce one active mapping per Coach/Athlete, preserve uniqueness for frozen InProgress execution on the same publication/session, remove redundant profile composite uniqueness unless a dependent FK is proven, and enforce publication immutability beyond status checks. DB-07/08 remain RPC target/child integrity work; DB-09–12 retain operational, privacy, notification and media contract work. No issue is marked Resolved and no SQL was changed or executed.

P4 route placement has been reviewed against the current GoRouter implementation. The design recommends preserving the existing six-branch Coach shell and adding a sibling Athlete shell with canonical route paths in P4 §21. No Flutter source was modified.

Historical note superseded by §§12–15: DB-01–DB-26 now have documented dispositions and cross-domain contracts; P4 route/shell recommendation is in §21; remaining blockers are listed in the latest status assessment.


## 14. Full P2 issue disposition pass — 2026-12-17

All DB-01–DB-26 now have explicit recommended disposition and closure evidence in the P2 design document. The review identifies five draft-level design changes (mapping lifecycle/cardinality, redundant profile uniqueness, frozen execution uniqueness, publication immutability), four integrity/RPC refinements (execution child ownership, revision target, lifecycle timestamps, idempotency replay), and remaining field/domain/operational contracts. None is marked Resolved; no executable SQL was changed or run.

P4 route placement is grounded in existing GoRouter files and the recommended canonical paths/shell are now documented in §21; no route code was changed. R-01–R-59 remain unrecoverable from the current source history without re-baselining; their IDs are not inferred from paragraph order.

Preparation remains documentation/design only and NOT READY FOR IMPLEMENTATION.


## 15. Cross-domain reconciliation checkpoint — 2026-12-17

P2/P3/P4 reconciliation identified and recorded the following: CoachProfile was absent from the P2 dictionary and now has a distinct private-by-default contract; preferences now align with R-145–R-150 and explicitly exclude notification preferences; goals preserve descriptive and quantitative forms; measurement type/unit/provenance, trends/comparisons and export revision requirements are explicit; personal schedule operations are constrained to R-123 without assuming delete/timed-entry semantics. P4 now includes UX-23 Coach professional profile and UX-24 Preferences/language. Test catalogue extended with CPRO-001–004, PREF-001–007, GOAL-006–007, MEAS-006–008, STAT-007–008, EXP-003 and CAL-005–006. All remain Not run.

The next work is to reconcile the remaining domains (identity/invitations, publication/media, execution/revisions, notifications, export/deletion, feature activation and legacy migration), then perform exact row-to-test/component mapping. Overall status remains NOT READY FOR IMPLEMENTATION.

## 12. Cross-domain closure update — 2026-12-17

P2/P3/P4 now contain:
- core lifecycle truth tables for mapping, invitation, relationship, publication, execution, goals, measurements, notifications, export/deletion and outbox;
- resource × actor × lifecycle authorization baseline and constraint/transaction dispositions;
- command contracts for mapping, invitations, relationship, publication, execution and corrections;
- cross-screen edge-state acceptance for outcome-unknown, concurrency, stale authorization and media/publication lifecycle;
- requirement-level traceability for R-60–R-233 with REQ-060–REQ-233 verification obligations; NFR-01–NFR-13 have a separate NFR-001–NFR-013 register;
- recommended Athlete shell and canonical route proposal, preserving the existing Coach shell and paths;
- repository settings inventory resolving the existing locale, reminder, notification, builder and Coach profile compatibility boundaries;
- CA-36–CA-42 handover tasks and updated dependency/estimation inputs.

Remaining preparation blockers are R-01–R-59 canonical ID recovery/re-baseline and UX-01–UX-03 identity/disclosure/media contracts. Remote Supabase parity and disposable DB runtime are pre-migration gates. D-05, D-07, D-09 and D-10 remain privacy/operational gates with named accountable role categories. P2–P5 remain In progress; no implementation or runtime tests have been executed.

## 13. Remaining aggregate operation pass — 2026-12-17

P2 conceptual aggregate inventory, P3 operation-level command contracts and P4 edge-state contracts now cover profile/preferences, goals/proposals, measurements/revisions, statistics, calendars, export/deletion, media and feature/migration operations. New verification cases include PROF-001/002, PREF-008–010, GOAL-008/009, MEAS-009, STAT-009/010, CAL-007, EXP-006, DEL-005, MEDIA-001 and MIG-006. All remain Not run.

P4 recommended route topology is recorded in §21: preserve Coach shell and add sibling Athlete shell. Preference inventory is grounded in current repository settings code. Remaining user-visible/product decisions are UX-01 identity resolution, UX-02 Coach disclosure and UX-03 media source/limits. R-01–R-59 still require original source recovery or controlled re-baseline. Readiness remains NOT READY FOR IMPLEMENTATION.

## 14. Early requirement re-baseline proposal — 2026-12-17

Created `docs/coach-athlete-requirement-rebaseline-proposal.md` to avoid fabricating R-01–R-59 mappings. It inventories 106 normative statements in Sections 2–9 as candidate BASE-001–BASE-106. Product owner must approve a controlled re-baseline or provide the original register; no legacy alias mapping is assumed. R-01–R-59 and D-01–D-03 crosswalk remain open.

## 15. DB-08 / DB-20 design recommendation update — 2026-12-17

P2 now records a narrow completed-execution correction field-path allowlist and a recommended server-side feature-assignment source. Repository inspection found billing entitlement infrastructure but no general Coach–Athlete feature flag service; billing entitlements are explicitly not reused. The proposed feature assignment defaults deny, is environment-scoped/operator-managed and never grants resource authorization. These are design recommendations; no SQL was changed.



## 16. Adopted baseline and revised readiness path — 2026-12-17

The Product Owner directed the team to proceed with the recommended solutions. The following dispositions supersede earlier roadmap statements that these were unresolved product decisions:

- BASE-001–BASE-106 are the canonical controlled early requirement inventory for the former R-01–R-59 narrative scope. No one-to-one legacy alias mapping is asserted.
- PD-UX-01 is resolved for MVP by invite-first onboarding, reuse of a profile already linked to the accepting Auth user, otherwise atomic profile creation; no unlinked-profile discovery/claim/auto-merge.
- PD-UX-02 is resolved by optional explicitly configured Coach display name only, generic fallback, and exclusion of all other Coach/Customer fields from invitation projections.
- PD-UX-03 is resolved by deferring publication media entirely from MVP. CA-13/CA-40 are future-scope tasks, not MVP blockers.

P2 §20, P3 §20, P4 §23, P5 §18 and verification §17 contain the adopted contracts and test obligations.

### Revised readiness gates
- Completed: 106-row BASE-001–BASE-106 crosswalk and D-01–D-03 reconciliation; no R-01–R-59 aliases fabricated.
- Engineering lead accepts the handover, assigns accountable implementers and produces estimates before sprint commitment.
- Platform/Database Engineering completes remote Supabase parity and disposable PostgreSQL/Supabase migration replay/RLS/concurrency validation before executable migration deployment.
- Privacy/Legal approval D-05 is required before deletion/retention-sensitive activation and production release; D-07/D-10 are operational release gates; D-09 is required before production invitation email activation.
- Publication media is excluded from MVP and requires a separate scope change to return.

**Current preparation assessment: READY FOR IMPLEMENTATION PLANNING, subject to final crosswalk QA and engineering handover acceptance.** This is not release readiness and does not imply runtime verification. No implementation is authorized by the roadmap itself.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.

## 17. Historical consolidated readiness path — superseded by §18

This section is the current roadmap status and supersedes earlier historical progress paragraphs that still described R-01–R-59 or PD-UX-01–03 as unresolved product decisions.

### Completed for implementation planning
- Product decisions: BASE-001–BASE-106 adopted; PD-UX-01/02/03 adopted; media excluded from MVP.
- P2: DB-01–DB-26 have consolidated design dispositions in the data dictionary §12. DB-12/24 are deferred; remaining technical and external evidence is classified, not marked passed.
- P3: command/query, transaction, lock, error, event, outbox, measurement author and personal-schedule boundaries consolidated in §22.
- P4: UX-01–UX-24 acceptance outcomes and verification references reconciled in §24; historical UX-01/02/03 open-question wording is superseded.
- P5: CA-01–CA-42 retained as planning backlog; CA-13/CA-40 deferred; CA-28 independent of CA-13.
- Verification/traceability: R-60–R-233 and BASE-001–BASE-106 have source rows; REQ/NFR entries are coverage obligations, not executable or passed tests. Domain suites remain Designed — not run.

### Remaining gates and owners
| Gate | Owner | Evidence | Timing |
|---|---|---|---|
| Engineering handover acceptance, owners, estimates and sequencing | Engineering Lead / workstream leads | Written acceptance and estimates | Before sprint commitment |
| Physical schema/RPC review and DB proof | Platform/Database + Backend | PostgreSQL-valid design, grants/RLS, migration replay, independent-account and concurrency tests | Before executable migration is considered deployable |
| Remote Supabase parity | Platform/Database | Authorized remote inventory and drift report | Before migration finalization |
| Disposable database runtime | Platform/Database | Pinned runtime and repeatable clean replay | Before DB validation |
| D-05 | Privacy/Legal | Retention/deletion/legal hold/backup policy | Before deletion activation and production release |
| D-07 | Platform/Operations | Numeric SLO/availability/RPO/RTO and restore proof | Before production commitment |
| D-09 | Platform/Operations | Provider/account/domain/sender/secrets and delivery evidence | Before production invitation email |
| D-10 | Platform/Operations | Workload model and capacity evidence | Before production rollout |

### Phase exit
F1–F5 document reconciliation and planning baseline are complete in this branch subject to independent review of the generated diffs. F6 requires engineering participation; F7 requires the authorized disposable/remote technical evidence above. No application code, executable migration, remote Supabase mutation, runtime test, merge or PR Draft-state change is authorized or claimed.

**Current status: READY FOR IMPLEMENTATION PLANNING; NOT READY FOR SPRINT COMMITMENT OR MIGRATION DEPLOYMENT until the corresponding gates are met.**


## 18. Operating model and readiness path — single owner (2026-12-18)

This section is authoritative and supersedes earlier references in this roadmap to Engineering Lead acceptance, workstream owners, team estimates or team participation.

### 18.1 Accountability
The project has one human contributor. The Project Owner is the Product Owner, Engineering Owner and sole implementer. All backlog decisions, estimates, sequencing, implementation, verification coordination and final self-review are owned by that person. Cursor may assist with analysis and implementation but does not replace owner review or acceptance.

No additional team, QA function, Platform/Database workstream or external Engineering acceptance is a prerequisite. Where an activity requires external authorization, vendor configuration, legal/privacy policy or infrastructure evidence, that dependency remains explicit; single ownership does not remove it.

### 18.2 Execution sequence
1. Complete self-review of the PR diff and confirm the adopted BASE/PD-UX decisions and MVP boundaries.
2. Select a bounded first slice from CA-01–CA-42 using dependencies and risk; keep CA-13/CA-40 deferred and preserve CA-28 independence from CA-13.
3. Estimate each selected task from actual repository touchpoints, data/RPC/RLS scope, UX surfaces, integration dependencies, test setup and migration/rollback risk. Record uncertainty rather than inventing precision.
4. Prepare the slice for Cursor with source requirements, design references, explicit non-goals, acceptance criteria, verification IDs and stop conditions.
5. Implement only after the slice is marked READY FOR IMPLEMENTATION. Review the diff and run the applicable checks before accepting it.
6. Treat schema/migration deployment and production release as separate readiness decisions with their own evidence.

### 18.3 Readiness states
| State | Meaning | Minimum evidence |
|---|---|---|
| READY FOR IMPLEMENTATION PLANNING | Documentation supports decomposition and estimation | Adopted baseline, traceability, design contracts and dependency map |
| READY FOR IMPLEMENTATION | A bounded slice may be implemented | Owner self-review; complete slice requirements/AC; dependencies resolved or explicitly gated; no unresolved product ambiguity |
| READY FOR MIGRATION | Database changes are safe to validate/deploy in the target context | Remote parity inventory, pinned disposable runtime, clean replay, catalog/grant/RLS/RPC and concurrency evidence |
| READY FOR RELEASE | The scoped capability is eligible for production release | Relevant automated/manual test evidence plus D-05/D-07/D-09/D-10 and rollout/rollback readiness |

These states are not interchangeable. Passing documentation review does not imply migration or release readiness.

### 18.4 External and evidence-dependent gates
The Project Owner is accountable for obtaining and recording evidence for remote Supabase parity, disposable database replay, RLS/grants/RPC/concurrency, D-05 privacy/legal policy, D-07 SLO/recovery, D-09 email-provider configuration and D-10 capacity. If an authoritative decision or environment access is unavailable, the dependent task remains blocked. Do not infer legal retention periods, numeric SLO/RPO/RTO, provider settings, workload capacity or successful test results.

### 18.5 Current disposition
The preparation package remains **READY FOR IMPLEMENTATION PLANNING**. Self-review, task-level estimation and first-slice selection are the remaining owner-controlled planning actions. No implementation, migration, remote mutation or release is authorized by this roadmap.


## 19. Self-review disposition and first-slice preparation (2026-12-18)

The self-review identified a blocking mismatch between PD-UX-01 and the current SQL/RPC identity model. The adopted UX creates/reuses AthleteProfile only during verified invitation acceptance, while the current DDL requires AthleteProfile before a Pending invitation can be stored. P4 COACH-01 and P3's mapping command have been corrected to remove pre-invitation profile selection/creation; P5 CA-04 now explicitly covers the missing identity-binding contract.

The first candidate is the Identity and explicit Customer mapping foundation (CA-01–CA-04). The Project Owner has approved same-normalized-email Pending invitations as the competing-invitation group (PD-UX-04), with atomic invalidation on successful acceptance; email is not a permanent identity and alias folding is prohibited. The Project Owner has also approved creating the Customer→AthleteProfile mapping only during verified acceptance (PD-UX-05); Pending invitations retain the owned Customer context and create no provisional mapping. CA-01 remote Supabase parity and CA-02 disposable database/runtime are evidence gates. CA-03/CA-04 remain design-finalization tasks for pending-invitation physical persistence, mapping archive/reactivation/cardinality, active-relationship conflict behavior, uniqueness and deterministic lock order. The slice remains **BLOCKED** until those contracts and CA-01/CA-02 evidence are complete.

No implementation, executable migration, remote mutation or test execution is authorized by this roadmap.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.

**Roadmap effect:** Include the acceptance-time Customer existence/ownership revalidation and atomic invalidation behavior in CA-04 design finalization and its verification cases. Do not treat this approval as implementation or migration authorization.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.

**Readiness effect:** PD-UX-07 closes this product rule only. CA-03/CA-04 schema, transaction, lock-order and runtime concurrency evidence remain open.



## 8. CA-03/CA-04 design completion update (2026-12-18)

CA-03/CA-04 logical design deliverable is complete and documented in **docs/coach-athlete-ca03-ca04-implementation-contract.md**. The next work is evidence collection (CA-01/CA-02), physical-schema reconciliation, then owner-reviewed DDL/RPC/RLS/grant implementation planning. Do not treat this as a passed environment gate or permission to mutate remote Supabase. Preserve the single-owner model: Project Owner performs estimates, self-review, implementation and acceptance; Cursor assists but does not approve.


## Historical addendum — CA-03/CA-04 design completion update (2026-12-18)

CA-03/CA-04 logical design deliverable is complete and documented in **docs/coach-athlete-ca03-ca04-implementation-contract.md**. Next work is evidence collection (CA-01/CA-02), physical-schema reconciliation, then owner-reviewed DDL/RPC/RLS/grant implementation planning. Do not treat this as a passed environment gate or permission to mutate remote Supabase. Preserve the single-owner model: Project Owner performs estimates, self-review, implementation and acceptance; Cursor assists but does not approve.


## 9. CA-01/CA-02 evidence sequence

Repository inventory is captured in **docs/coach-athlete-ca01-ca02-environment-readiness.md**. CA-01 remote parity is blocked on Supabase connection and Project Owner confirmation of the target environment. CA-02 is blocked on pinning Supabase CLI/PostgreSQL versions and establishing a disposable reset/replay harness. Do not mark either gate passed based on repository-only inspection. The first connected Supabase operation is read-only inventory; no migration, DDL, DML, branch creation or settings mutation is included in that authorization.

## 10. Current RTI readiness decision — 2026-12-18

This section supersedes earlier roadmap status where it conflicts with the latest CA-01/CA-02 evidence and the authoritative CA-03/CA-04 contract.

### First-slice readiness
- PD-UX-01–PD-UX-08 are approved; the logical identity/invitation/mapping/block/relationship contract is complete.
- CA-01 remote inventory is complete. The `access_waitlist` ledger gap is closed by accepted historical exception; no repair or replay is permitted.
- Repository evidence confirms current Flutter Customer/measurement/workout/note/maximal/custom-exercise persistence uses `coach_entities` with Drift as cache. Normalized tables remain preserved; external consumers/provenance remain unknown and are outside the first-slice write scope.
- CA-02 runtime contract is complete, but replay, PostgreSQL, RLS and independent-session concurrency tests are Not run / Blocked.
- Physical DDL, exact RPC signatures and grants/RLS remain a non-executable design task. Existing SQL draft is not a migration baseline.

### Readiness matrix
| Level | Status | Exit condition |
|---|---|---|
| Product/requirements | Ready | Approved decisions and traceability retained |
| Logical design | Ready | CA-03/CA-04 contract |
| Implementation planning | Ready | Bounded scope, dependencies, task AC and Cursor handover |
| Physical DB implementation | Blocked | Physical design review plus authorized runtime/Auth evidence |
| Migration | Blocked | Clean replay, catalog, grants/RLS and concurrency proof |
| Release | Blocked | Applicable security, privacy, email, operations and capacity evidence |

**Current decision:** The first slice is ready for implementation design and task breakdown, but not RTI for database implementation. The overall Coach–Athlete program must not be labelled RTI until the affected slice's physical design and evidence gates are closed. No implementation or remote mutation is authorized by this roadmap update.


Physical-design handover: `docs/coach-athlete-ca03-ca04-physical-design-proposal.md`. This is a non-executable proposal for owner review, not final DDL or migration approval.

## 11. CA-02 GitHub Actions runtime route — 2026-12-18

The lack of local Docker and a disposable hosted Supabase project does not prevent a disposable runtime from being created. The repository already uses GitHub Actions on `ubuntu-latest`; official Supabase documentation supports running the local stack and database tests from GitHub Actions. The repository is public and standard GitHub-hosted runners for public repositories are documented as free and unlimited.

**Route:** dedicated GitHub Actions job → ephemeral `ubuntu-latest` runner → local-only Supabase stack → clean migration replay → pgTAP/catalog/RLS suites → independent-session concurrency harness → redacted evidence artifacts.

No hosted project, production credentials or local Docker is required. The dedicated workflow/test harness is not yet created or executed; this is a future implementation task, not current test evidence. See CA-02 §15.

## 12. Bounded identity/mapping RTI package — 2026-12-18

The first-slice physical and task-level handover is consolidated in **`docs/coach-athlete-ca03-ca04-rti-implementation-package.md`**. This supersedes earlier roadmap wording that CA-03/CA-04 physical decisions and task breakdown remain wholly open.

- CA-01's `access_waitlist` ledger gap is closed for this bounded slice by the Project Owner's accepted historical exception. No repair or SQL replay is permitted.
- CA-01 normalized-table provenance and Critical RLS findings remain separate and must not be touched by this slice.
- CA-03/CA-04 logical contract is complete; physical target and PHY-01–PHY-08 dispositions are specified in the RTI package and physical-design proposal §11.
- RTI-01–RTI-10 define the bounded implementation task sequence, acceptance criteria and verification references.
- CA-02 GitHub Actions local-runtime route is documented, but workflow/runtime/tests remain Not run. These are mandatory before database-change acceptance/deployment, not evidence that may be assumed.
- D-05/D-07/D-09/D-10 remain gates for their affected deletion, operations, email and rollout capabilities.
- PD-UX-08 is adopted: block checks use exact mappings at invitation creation and Auth-linked profile resolution at acceptance; no email-based profile lookup. Block history and shared pair-lock enforcement are part of the bounded implementation slice.
- Project Owner self-review and acceptance of physical decisions remain pending.

**Current readiness:** RTI package prepared for Project Owner review; not yet marked READY FOR IMPLEMENTATION until the owner completes RTI package §13. READY FOR MIGRATION and READY FOR RELEASE remain separate and blocked by their applicable evidence gates. No implementation or remote mutation is authorized by this roadmap update.


## 13. Project Owner review complete and bounded RTI status — 2026-12-18

The Project Owner confirmed the complete PR #347 diff review is complete and acceptable. Physical design §§3–10 and the RTI-01–RTI-10 task plan were previously approved. Initial estimates and repository touchpoint evidence are recorded in RTI package §11.1.

**Bounded CA-03/CA-04 identity and mapping foundation: READY FOR IMPLEMENTATION.** Base effort is estimated at 23–37.5 person-days; the planning envelope including contingency is approximately 27–45 person-days. RTI-01 is the first task and must confirm the complete Customer CRUD/delete surface, including the observed Flutter soft-delete implementation and any external hard-delete path.

This does not mean READY FOR MIGRATION or READY FOR RELEASE. CA-02 disposable runtime, Auth, Vault/pgcrypto, RLS/grants and concurrency proof remain mandatory before database-change acceptance/deployment. D-05/D-07/D-09/D-10 remain applicable capability/release gates. No implementation or remote mutation was performed as part of this readiness update.
