# Coach–Athlete — Preparation Status & Readiness Assessment

**Assessment date:** 2026-12-18  
**Branch:** `feature/coach-athlete-schema-draft`  
**PR:** #347 — Open, Draft  
**Authorization boundary:** Documentation/design only. No feature implementation.

## 1. Executive assessment

The preparation package has been reconciled for implementation planning against the adopted product baseline and controlled early-requirement re-baseline. It is **READY FOR IMPLEMENTATION PLANNING under a single-owner model**; owner self-review, task-level estimates, pre-migration evidence and release gates remain outstanding.

The most important finding is that the initial technical design drafts did not cover the full approved MVP: profile management, goals/proposals, measurements/corrections, statistics, calendar/personal scheduling, export/deletion, progressive feature activation and full notification routing were not adequately represented. These gaps are now documented in P2–P5, but the design work and row-level traceability remain incomplete.

No application code, executable migration, deployed Supabase object, provider configuration, production data change or runtime test has been created/executed/claimed.

## 2. Phase status

| Phase | Status | Evidence | Remaining exit work |
|---|---|---|---|
| P0 Product Discovery & Requirements | Complete | Approved baseline R-01–R-233, D-01–D-10 | Reopen only on proven contradiction/change request |
| P1 Technical Baseline & Repository Analysis | Complete | M0 and M1 reports | Remote Supabase/runtime gates remain external |
| P2 Database & Security Design | Design baseline complete for planning | P2 data dictionary §12 and security design §21 | Physical schema/RPC finalization and runtime proof remain engineering gates |
| P3 Backend & Integration Design | Design baseline complete for planning | P3 §22 consolidates command/query and conservative boundaries | Exact RPC/types, provider wiring and runtime proof remain engineering work |
| P4 Flutter & UX Design | Design complete for planning | UX-01–UX-24 acceptance summary in P4 §24 | UI implementation, accessibility and runtime tests remain future engineering work |
| P5 Implementation Handover & Readiness | Planning package prepared; owner self-review pending | CA-01–CA-42, traceability and verification rules reconciled | Project Owner self-review, estimates and sequencing |

## 3. Material design gaps now recorded

P2 DB-13–DB-26 cover:
- Athlete-managed profile fields and identity lifecycle;
- goals and proposals;
- measurement events, revisions and voiding;
- export and deletion workflows;
- statistics source-of-truth and derived-data rules;
- calendar and personal scheduling;
- complete notification event routing;
- progressive feature activation and migration;
- lifecycle timestamp integrity;
- idempotency replay authorization;
- invitation email canonicalization;
- immutable private media asset contract;
- post-revocation access to personal/derived data;
- outbox retry/dead-letter/lease semantics.

The existing SQL draft contains only a subset of the approved MVP data model. It must not be used as a migration baseline without completing these domains and resolving DB-01–DB-26.

## 4. Artifacts created or updated

- `coach-athlete-preparation-roadmap.md`
- `coach-athlete-p2-database-security-design.md`
- `coach-athlete-p3-backend-integration-design.md`
- `coach-athlete-p4-flutter-ux-design.md`
- `coach-athlete-p5-implementation-handover.md`
- `coach-athlete-requirements-traceability.md`
- `coach-athlete-verification-and-cursor-handover.md`
- `coach-athlete-technical-implementation-plan.md` — clarified as future implementation reference

The traceability register contains individual source rows for R-60–R-233 and BASE-001–BASE-106. However, the broad REQ verification entries are coverage obligations, not fully decomposed executable assertions; R-233's requirement-to-story-to-test-to-component links must be completed at slice level.

## 5. External gates and evidence status

| Gate | Status | Required evidence |
|---|---|---|
| Remote Supabase parity | Not verified | Authorized remote migration/schema/grant/RLS/Storage/function inventory |
| Disposable PostgreSQL/Supabase runtime | Not verified | Pinned runtime/CLI, healthy disposable stack and migration replay |
| RLS/pgTAP/concurrency suite | Not run | Executed automated test results from isolated DB environment |
| D-05 privacy/legal | External approval required | Approved retention/deletion/legal-hold/backup propagation policy |
| D-07 operational targets | Open | Numeric SLO, availability, RPO/RTO based on workload and infrastructure |
| D-09 email | Open | Selected provider/account/domain/sender/secrets and rate-limit configuration |
| D-10 capacity | Open | Low/base/high workload estimates and tested capacity assumptions |

These gates do not prevent continued documentation design, but remote parity and a real DB environment are required before the schema can be finalized as executable migrations. D-05/D-07/D-09/D-10 remain implementation/release dependencies.

## 6. Implementation backlog readiness

The P5 epic list has been expanded to cover the full approved MVP:
1. Identity and explicit Customer mapping.
2. Invitation and relationship lifecycle.
3. Publication and immutable snapshots.
4. Athlete execution lifecycle.
5. Goals and measurements.
6. Statistics, calendar and dashboards.
7. Notifications, media, export and deletion.
8. Flutter Coach/Athlete journeys.
9. Legacy compatibility and rollout.

This is a dependency-aware decomposition, not an implementation authorization. Task-level acceptance criteria, test IDs, estimates and accountable owners remain to be assigned after P2–P4 closure.

## 7. Decisions and constraints that must not be reopened implicitly

- `coach_entities` remains private and owner-only.
- Customer and AthleteProfile remain distinct; mapping is explicit.
- One active Coach per Athlete; dual-capability accounts are allowed.
- Invitation acceptance requires authenticated verified email matching the recipient.
- First successful acceptance invalidates competing Pending invitations.
- Publication snapshots are immutable and athlete-specific.
- Media uses private immutable revisions, non-reused object keys and short-lived signed URLs.
- Execution is a separate aggregate; performed sets only; explicit reps/load unit/RPE rules apply.
- Completed executions are corrected through append-only revisions.
- Relationship revocation freezes InProgress executions and removes former Coach access to personal execution data and derived aggregates.
- No offline write outbox, push/digest/reminders, billing dependency, social features, clinical features, e1RM/normalization, external fitness imports, appointment booking, cross-athlete ranking or multiple active Coaches in MVP.

## 8. Required next preparation work

1. Complete P2 data dictionary for every approved MVP aggregate and field-level sensitivity/ownership.
2. Resolve or explicitly gate DB-01–DB-26; review lock order, constraints, state timestamps, immutable triggers, RLS/grants and SECURITY DEFINER contracts.
3. Reconcile P3 command/query/event contracts against every P2 aggregate and R-70–R-75 notification routing.
4. Complete P4 field-level screen specs, route placement, validation, loading/empty/error/conflict/denied states and date/time examples.
5. Convert the range-level traceability baseline into row-level R-01–R-233 mapping with test IDs.
6. Complete P5 task breakdown, dependency graph, estimation inputs, ownership and final Cursor handover.
7. Obtain remote Supabase and disposable DB evidence before declaring schema design ready for executable migration work.

## 9. Latest SQL draft cross-review

Added `docs/coach-athlete-sql-draft-cross-review.md` after a static cross-review of the current schema SQL, security/RPC draft, and P2/P3 contracts. The review inventories the 15 tables currently proposed and records ten additional cross-document findings (SQLX-01–SQLX-10), notably the absence of concrete schema contracts for goals/proposals, measurements/revisions, calendar/personal schedule, export/deletion, preferences and server-side feature activation. It also records that profile persistence is currently an identity shell and that RPC/query coverage must be reconciled across all aggregates.

This is static document review only. No SQL parser, PostgreSQL/Supabase runtime, migration replay, RLS test, concurrency test, or remote schema comparison was run. DB-01–DB-26 remain open pending explicit disposition. Overall readiness is unchanged.

## 10. P3 aggregate contract reconciliation

Expanded `docs/coach-athlete-p3-backend-integration-design.md` with a command/query coverage matrix for profile, preferences, goals/proposals, measurements, statistics, publication and personal calendars, export, deletion, notifications, media, feature activation, migration and operational records. Added common success/error envelope requirements, pagination/time-window rules, candidate cross-aggregate lock ordering and explicit P3 closure checks. These are design contracts; no deployed RPC signatures or runtime behavior are claimed.

P3 remains In progress pending reconciliation with P2 field contracts, P4 field-level UX acceptance and complete row-level requirement traceability. P2 remains In progress; DB-01–DB-26 are still Open.

## 11. Final readiness decision

**Decision: NOT READY FOR IMPLEMENTATION.**

Reason: the core design and traceability package has been substantially completed, but R-01–R-59 still require original-source recovery or approval of the controlled BASE re-baseline; UX-01 identity/profile resolution, UX-02 Coach disclosure and UX-03 media source/limits remain product/privacy contracts; field/type catalogues and external database parity evidence remain open. P2 DB-01–DB-26 have dispositions but are not runtime-verified or marked Resolved. Remote Supabase parity and disposable database runtime remain unverified.

This assessment is not a request to start implementation. The current authorized work remains preparation only. PR #347 must remain Draft and unmerged.


## 12. Preparation progress update — 2026-12-17

P4 and P5 artifacts were expanded after the prior assessment:

- P4 now includes field-level UX acceptance contracts for UX-01–UX-24: data projections, actions, validation rules, state behavior, acceptance criteria and candidate verification IDs. Date-only values, canonical instants, timezone/DST, explicit units, locale-aware numeric entry and missing-versus-zero semantics are documented. Route placement and UX-01–UX-06 remain open where repository or product evidence is required.
- Requirements traceability now includes an individual row for R-01–R-233. R-60–R-233 are extracted from individually declared source statements. R-01–R-59 are marked GAP because the current canonical source expresses the early requirements in sections but does not individually bind each ID to a statement. The mapping for R-60–R-233 is still domain-level for design and candidate test references, not one-to-one proof.
- P5 now contains 35 planning task IDs (CA-01–CA-35), dependency chain, acceptance evidence, verification references and accountable role categories. No individuals, estimates, dates or assignments are invented.

### Updated phase assessment

| Phase | Status | Current evidence | Remaining work |
|---|---|---|---|
| P0 | Complete | Product baseline and decision register | Recover R-01–R-59 ID-to-text traceability without changing approved behavior |
| P1 | Complete for repository preparation | M0/M1 reports | Remote Supabase parity and disposable DB evidence remain external |
| P2 | In progress | Data dictionary, SQL cross-review, DB-01–DB-26 register | Resolve DB-01–DB-26 with explicit schema/RLS/RPC/constraint evidence |
| P3 | In progress | Aggregate command/query coverage and event contracts | Exact signatures, transaction/error mapping and P2/P4 reconciliation |
| P4 | In progress | UX-01–UX-22 field-level acceptance matrix | Repository route review; resolve/carry UX-01–UX-06; reconcile every requirement and localization/accessibility tests |
| P5 | In progress | 35 task IDs, dependencies, test catalogue, traceability register | One-to-one requirement/test/component mapping; R-01–R-59 recovery; final cross-document consistency and gate ownership |

**Readiness remains NOT READY FOR IMPLEMENTATION.** No code, executable migration, remote Supabase mutation or test execution was performed as part of this update. All verification catalogue cases remain Not run. PR #347 remains Draft and unmerged.


## 13. P2 DB-01–DB-12 disposition and P4 routing review — 2026-12-17

A static cross-review of the current DDL and security/RPC draft has added an evidence-based disposition for DB-01–DB-12 in `coach-athlete-p2-database-security-design.md`:
- Design change required: DB-01 mapping lifecycle, DB-02 active mapping cardinality, DB-04 redundant composite uniqueness, DB-05 frozen execution uniqueness, DB-06 publication immutability.
- RPC contract refinement: DB-07 execution child invariants and DB-08 revision target integrity.
- Operational/external/cross-document closure: DB-03 identity lifecycle, DB-09 outbox retry/dead-letter, DB-10 deletion classification/D-05, DB-11 notification routing, DB-12 media source/attachment contract.
- None is marked Resolved. Runtime validation remains not performed.

P4 now includes a repository routing review based on `app_routes.dart`, `app_paths.dart`, `app_navigation.dart`, `go_router_config.dart` and the existing navigation tests. The review identifies the six-branch Coach shell, current Customer/Workout/Calendar/Settings paths, and recommends logical placement for UX-01–UX-22 without inventing final route strings. Exact Athlete shell topology, route prefixes and path names remain open. No application routes were changed.

**Readiness remains NOT READY FOR IMPLEMENTATION.** P2 DB-01–DB-26 remain open; P3/P4/P5 remain In progress; R-01–R-59 still require source recovery; all verification tests remain Not run; remote Supabase parity and disposable DB runtime remain unverified. Documentation/design only.


## 14. Full P2 DB-01–DB-26 disposition pass — 2026-12-17

The P2 design document now contains evidence-based disposition tables for all DB-01–DB-26. Key recommendations include active-only Coach/Athlete mapping uniqueness, frozen InProgress execution uniqueness across the exact publication/session key, immutable publication columns with narrow lifecycle transitions, parent-locked execution child validation, same-execution revision target allowlists, and a complete resource-level revocation matrix. The remaining domains have explicit field, lifecycle, authorization, event, retry, media and deletion evidence requirements.

**No DB issue is marked Resolved.** DB-01/02/04/05/06 require design changes; DB-07/08/21/22 require integrity/RPC refinement; the remaining issues require domain, cross-document, external or operational evidence. No SQL was edited or executed. P2 remains In progress.


## 15. P2–P3–P4 cross-domain reconciliation — 2026-12-17

A targeted comparison of R-118–R-150 against the P2 dictionary, P3 aggregate contracts and P4 screen matrix found concrete gaps and corrected them:
- CoachProfile was missing as a distinct aggregate despite R-141/R-143. P2 now defines its ownership/private-by-default projection; P3 requires own read/update; P4 adds UX-23.
- Preferences are bounded to R-145–R-150, including shared theme, context-specific navigation, language fallback and synced/local classification. Granular notification preferences are explicitly excluded; P4 adds UX-24.
- Goal contracts now distinguish quantitative/descriptive goals and require compatible value/unit validation.
- Measurement contracts now explicitly include R-134 categories/custom types, manual/import provenance, trend grouping, missing dates, compatible comparisons and R-140 revision export. Type/unit/precision catalogue remains open.
- Personal schedule operations no longer imply generic delete/timed-entry support beyond R-123.
- P4 decision references were renamed DEC-UX-04/05 to avoid collision with UX screen IDs.
- Added CPRO/PREF/GOAL/MEAS/STAT/EXP/CAL test scenarios; all remain Not run.

This is a consistency correction, not phase closure. Exact profile fields, measurement catalogue, preference persistence classification and personal schedule details remain open. R-01–R-59 remain a source-recovery gap; full row-level test/component mapping is incomplete. Overall readiness remains NOT READY FOR IMPLEMENTATION.

## 16. Readiness blockers and closure ownership — 2026-12-17

The cross-domain design and traceability package has advanced, but the following are the remaining material blockers. They are intentionally not marked closed without the required source or external evidence.

| Blocker | Classification | Recommended resolution | Accountable role | Required evidence | Blocks |
|---|---|---|---|---|---|
| R-01–R-59 ID-to-statement mapping | Product traceability / source integrity | Recover the original approved requirement register. If unavailable, create a controlled re-baseline with new stable IDs and an explicit supersession map; do not infer old IDs from paragraph order | Product owner + BA | Approved canonical statements and mapping/supersession record | Full readiness / R-233 compliance |
| UX-01 AthleteProfile discovery/creation | Identity/privacy product contract | No public directory or email-based identity inference. Define invite-first claim/creation flow and explicit handling of pre-existing unlinked profiles before finalizing mapping cardinality | Product owner + privacy + backend | Approved sequence diagram, profile lifecycle and duplicate-resolution rule | Identity/invitation implementation slice |
| UX-02 Coach identity shown to invitee | Privacy/disclosure product contract | Default to minimum invitation context; approve exact display fields and source (CoachProfile vs business identity) before exposure | Product owner + privacy | Field-level disclosure allowlist and invitation projection | Invitation UI/email slice |
| UX-03 Media source/selection and limits | Product/technical contract | Define supported asset source, allowed types, size/dimension limits, ownership and fallback. Keep existing backup bucket separate | Product owner + platform + security | Media contract and operational limits | Media upload/selection slice |
| Remote Supabase parity | External environment evidence | Obtain authorized read-only inventory of schema, migrations, grants, RLS, functions and Storage; reconcile drift | Platform/database owner | Signed inventory and drift report | Safe migration design |
| Disposable PostgreSQL/Supabase runtime | External environment evidence | Provision pinned disposable environment and repeatable reset; run migration replay and catalog checks in authorized engineering environment | Platform/database owner | Versioned runtime, clean replay and health evidence | Executable schema validation |
| D-05 privacy/legal | External legal gate | Approve category retention, legal basis/holds, deletion, backup propagation and restore reapplication; no periods inferred | Privacy/legal owner | Approved policy and category matrix | Deletion implementation details / release |
| D-07 SLO/recovery | Operational gate | Set numeric SLI/SLO, availability, RPO/RTO after workload and infrastructure validation | Platform/operations | Approved service objectives and restore evidence | Production sizing/release |
| D-09 email provider | Operational gate | Select provider/account/domain/sender/secrets and rate limits; retain vendor-neutral adapter | Platform/operations | Provider configuration and delivery test | Invitation email delivery |
| D-10 capacity | Operational gate | Estimate low/base/high workloads and validate capacity against pilot telemetry | Platform/operations | Workload model and sizing evidence | Infrastructure sizing/release |

The first four items prevent a truthful full READY FOR IMPLEMENTATION decision. External environment/legal/operational gates may be carried as explicit preflight or release gates only where the affected implementation slice can be isolated safely. No external evidence is claimed here.

## 17. Existing settings compatibility review — 2026-12-17

Inspected current main-branch settings sources: UserPreferencesRepository, SettingsPrefsKeys, LocalizationSettingsScreen, PersonalInfoScreen and settings workout preferences. The review narrows previously broad preference ambiguity:
- Locale is a candidate account-level preference and currently stored locally/backup-exported; remote sync is not assumed.
- Existing notificationsEnabled must not suppress mandatory Coach–Athlete notification events (R-149).
- Existing calendar reminder settings are excluded from this feature (R-127).
- Workout-builder, Coach tools, maximal rounding, pinned/recent exercise settings remain Coach-context/local.
- CoachProfile candidate local fields are displayName, phone, bio, avatarUrl and website; email remains Auth-managed, subscriptionPlan excluded. No automatic migration or Athlete disclosure is approved.
- Theme persistence source remains to be verified in its controller/provider before defining a new preference key.
This resolves the preference scope conflict but does not approve remote field persistence or CoachProfile disclosure.

## 18. Requirement-level traceability and route/settings closure — 2026-12-17

A source-driven pass extracted all 174 individual statements R-60–R-233 from the canonical product baseline and replaced placeholder text in the traceability table. Each now has a dedicated REQ-060–REQ-233 verification obligation, design references, journey/screen, components, implementation task range, dependency/decision and scope classification. R-221–R-223 are explicitly deferred/non-goal boundaries; R-228 is an explicit MVP exclusion. NFR-01–NFR-13 now have a separate individual register and NFR-001–NFR-013 verification obligations.

R-01–R-59 were checked against the available Git history for coach-athlete-experience.md. The initial approved source commit and subsequent consolidation commits do not contain individually addressable R-01–R-59 statements. This remains a genuine source/re-baseline blocker; IDs have not been reconstructed from paragraph order.

P4 now recommends a separate Athlete shell alongside the unchanged six-branch Coach shell, with canonical route paths and ROUTE-001–010 test obligations. DEC-UX-05 is design-resolved by recommendation. DEC-UX-04 uses the device/system timezone for display, UTC instants for timestamps and date-only values without timezone conversion. UX-06 explicitly excludes new product analytics events; only privacy-minimized technical telemetry remains. UX-01–UX-03 remain unresolved product/privacy/asset-contract gates.

Repository settings were inspected to constrain the preference design. Locale is a candidate account-level preference; existing Coach builder/tool settings remain Coach-context/local; calendar reminders are excluded; the legacy global notification toggle must not suppress mandatory Coach–Athlete notifications; CoachProfile fields remain candidates only and are not automatically migrated or disclosed.

Overall status remains NOT READY FOR IMPLEMENTATION.

## 19. Remaining aggregate command and schema pass — 2026-12-17

P2 now contains a conceptual relational inventory for CoachProfile/preferences, goals/proposals, measurements/revisions, Athlete personal schedule, export/deletion and category ledger, derived statistics, feature assignments and immutable media assets. P3 now defines operation-level contracts for those aggregates, including permissions, atomicity, typed outcomes and worker/operator boundaries. P4 includes edge-state behavior and route contracts. Verification catalogue now covers additional goal, measurement, statistics, calendar, export, deletion, media, feature-flag and migration scenarios.

Remaining open product decisions are now isolated to UX-01 (identity discovery/creation and pre-existing unlinked profile handling), UX-02 (Coach identity disclosure to invitee), and UX-03 (media source/selection and limits). These are not silently resolved by technical assumptions. P2/P3/P4/P5 remain In progress; all new tests remain Not run.

## 20. Early requirement recovery proposal — 2026-12-17

The source/history review confirms that legacy R-01–R-59 cannot be reconstructed as an ID-to-statement mapping from the available commits. A controlled re-baseline proposal has been created at `docs/coach-athlete-requirement-rebaseline-proposal.md`. It extracts 106 normative bullet statements from product baseline Sections 2–9 as proposed BASE-001–BASE-106, with source section and line references. These are not approved IDs and are not aliases for R-01–R-59. Recommended resolution is product-owner approval of the controlled re-baseline if the original register cannot be recovered, followed by a D-01–D-03 crosswalk update. This remains a full-readiness blocker.


## 21. Current phase status — consolidated

| Phase | Status | Exit assessment |
|---|---|---|
| P0 Product discovery | Complete with traceability carry-forward | Product baseline and D-01–D-10 consolidated; early R-01–R-59 crosswalk remains a controlled re-baseline gate, not a reopened product behavior decision |
| P1 Technical baseline | Complete for repository inspection | Local repository baseline documented; remote Supabase parity and disposable DB evidence are pre-migration gates |
| P2 Database/security | In progress | DB-01–DB-26 dispositions, lifecycle truth tables, authorization matrix and conceptual aggregate inventory documented; measurement/profile/media catalogues and physical counterparts/runtime proof remain open |
| P3 Backend/integration | In progress | Core and remaining aggregate command contracts, event/error/lock/retry boundaries documented; unresolved product gates and exact implementation schema types remain |
| P4 Flutter/UX | In progress | UX-01–UX-24, edge states, route recommendation and settings compatibility documented; UX-01–UX-03 remain gates |
| P5 Handover/readiness | In progress | CA-01–CA-42, requirement-level REQ-060–233, NFR-001–013 and verification catalog prepared; R-01–59 crosswalk and gate acceptance remain |

**Current readiness remains NOT READY FOR IMPLEMENTATION.** No application code, executable migration, remote Supabase object, or test run has been created or changed by this preparation work.



## 22. Historical readiness and ownership assessment — superseded by §23

This section supersedes earlier status statements in this file that describe R-01–R-59, PD-UX-01, PD-UX-02 or PD-UX-03 as awaiting Product Owner decisions.

### 22.1 Product decision closure
The Product Owner instructed the team to proceed using the recommended solutions. The following are adopted:
- BASE-001–BASE-106 are the canonical early requirement inventory for the former R-01–R-59 narrative scope. No legacy ID alias mapping is claimed.
- PD-UX-01: invite-first; reuse only a profile already linked to the accepting Auth user, otherwise create one new profile atomically. No unlinked-profile discovery, claim or auto-merge in MVP.
- PD-UX-02: invitation disclosure is limited to optional explicitly configured Coach display name, with generic fallback and no other Coach/Customer fields.
- PD-UX-03: publication media is deferred from MVP. No MVP media upload, storage policy, signed URL or media UI work.

P2 §20, P3 §20, P4 §23, P5 §18 and verification §17 now record these decisions. The recommendation package contains the decision authority and implementation consequences.

### 22.2 Phase status
| Phase | Current status | Assessment |
|---|---|---|
| P0 Product discovery | Complete with controlled early baseline | BASE inventory adopted; legacy R-01–R-59 retained as unrecoverable historical identifiers. |
| P1 Technical baseline | Complete for repository inspection | Remote Supabase parity and disposable runtime remain pre-migration engineering gates. |
| P2 Database/security | Design handover substantially complete; runtime validation pending | DB-01–DB-26 have design dispositions; physical SQL, grants, RLS and concurrency remain unverified. |
| P3 Backend/integration | Design handover substantially complete | Command/query, event, error, idempotency and lock contracts documented; implementation signatures/runtime behavior not yet verified. |
| P4 Flutter/UX | UX baseline complete for MVP scope | PD-UX-01/02 adopted; media excluded; route and screen acceptance catalogue documented. |
| P5 Handover/readiness | Conditional handover | Task catalogue and dependencies exist; engineering estimates/acceptance remain an external handover action. |

### 22.3 Remaining gates — correctly classified
| Gate | Classification | Owner role | Evidence / activation condition |
|---|---|---|---|
| BASE statement-to-design/test/task linkage | Final documentation QA | BA + engineering | Validate all 106 IDs inherit a non-empty domain-specific design, verification and task mapping; unresolved coverage is tracked per implementation task. |
| D-01–D-03 cross-reference reconciliation | Final documentation QA | BA | Replace unsupported legacy R-ID references with decision IDs and BASE statement references where the exact legacy mapping is unavailable. |
| Engineering handover acceptance/estimates | Planning gate | Engineering lead | Review task dependencies, assign owners and produce estimates before sprint commitment. |
| Remote Supabase parity | Pre-migration gate | Platform/Database Engineering | Authorized schema/migration/grant/RLS/function/Storage inventory against target project. |
| Disposable PostgreSQL/Supabase replay and RLS/concurrency | Pre-migration technical gate | Platform/Database Engineering | Pinned runtime; clean migration replay; catalog, grants, RLS, RPC and concurrency evidence. Must be completed before executable migration deployment, not by Product Owner. |
| D-05 privacy/legal | Production release and deletion activation gate | Privacy/Legal | Approved retention/deletion/backup propagation and legal-basis matrix before enabling deletion or retention-sensitive production behavior. |
| D-07 SLO/recovery | Production operations gate | Platform/Operations | Workload-backed numeric SLO, availability, RPO/RTO and restore rehearsal before production commitment. |
| D-09 email provider | Production invitation delivery gate | Platform/Operations | Provider/account/domain/sender/secrets/rate-limit setup before production email delivery is enabled. |
| D-10 capacity | Production sizing gate | Platform/Operations | Workload assumptions and capacity evidence before rollout. |
| Media | Deferred scope | Product Owner | Reopen only through an approved change request. |

### 22.4 Readiness decision
**Status: READY FOR IMPLEMENTATION PLANNING; implementation may begin only against the adopted MVP baseline and with the slice-specific gates above enforced.** The package is not release-ready, and this status does not certify the SQL draft, remote Supabase parity, RLS, concurrency, CI or any test as passed.

A full unconditional engineering handover cannot be claimed until engineering accepts the package, assigns owners and supplies estimates. The external technical and legal gates are not falsely marked complete; they are carried as explicit pre-migration or release gates with accountable roles.

No application code, executable migration, remote Supabase mutation, test execution, merge or PR Draft-state change was performed.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.

## 23. Current authoritative status — single-owner model (2026-12-18)

This section supersedes historical readiness and ownership statements in §§1–22 wherever they conflict with the current single-owner operating model and the adopted product/technical baseline. Earlier references to an Engineering Lead, workstream leads, team acceptance or team-owned estimates are historical process assumptions, not current project dependencies.

### Governance and accountability
- The project has one human contributor. The Project Owner is also the sole Engineering Owner and implementer.
- Product decisions, backlog ordering, effort estimates, implementation sequencing and self-review are owned by the Project Owner.
- No separate Engineering Lead, workstream owner, QA team, Platform team or external engineering acceptance is assumed.
- Cursor is an implementation environment/agent, not an accountable approver. Its output remains subject to the Project Owner's review and verification.
- Single ownership does not waive independent evidence requirements, security controls, privacy/legal decisions, or operational gates.

### Phase status
| Area | Current status | Evidence / boundary |
|---|---|---|
| Product baseline and early requirement re-baseline | Complete for planning | BASE-001–BASE-106 adopted; R-01–R-59 historical/unrecoverable, not aliases |
| PD-UX-01/02/03 | Adopted | Invite-first identity; minimal Coach disclosure; media deferred from MVP |
| P2 Database/security design | Design baseline complete for planning | DB-01–DB-26 dispositions consolidated; no runtime/physical schema certification |
| P3 Backend/integration design | Design baseline complete for planning | Command/query and conservative behavior contracts consolidated; exact RPC/types and technical proof remain work items |
| P4 Flutter/UX | Design complete for planning | UX-01–UX-24 acceptance summary in P4 §24; no Flutter implementation or accessibility test execution |
| P5 handover/backlog | Planning package prepared for single-owner execution | CA-01–CA-42; CA-13/40 deferred; Project Owner owns estimates, sequencing and self-review |
| Traceability and verification | Design baseline complete for planning | R-60–R-233 and BASE rows linked; REQ/NFR are coverage obligations; concrete suites designed, not run |

### Self-review and planning checklist
- [ ] Project Owner has reviewed the complete PR diff and confirmed the adopted product baseline remains intact.
- [ ] Project Owner has selected the first implementation slice from the dependency graph and recorded explicit exclusions.
- [ ] Project Owner has estimated CA tasks using affected code, data, integration, UX, test and migration scope; no estimates are fabricated in this document.
- [ ] Project Owner has reviewed Cursor handover instructions, task acceptance criteria and verification references.
- [ ] Project Owner has recorded any remaining product/technical decision as an explicit blocker rather than allowing implementation-time inference.

Completion of this checklist can establish **READY FOR IMPLEMENTATION** only for a bounded, unblocked implementation slice. It does not establish migration or release readiness.

### Technical and operational evidence gates
| Gate | Accountable party | Required evidence | Blocks |
|---|---|---|---|
| Remote Supabase parity | Project Owner, using authorized access | Current schema/migration/grant/RLS/function/Storage inventory and drift report | Finalizing executable migrations against remote state |
| Disposable PostgreSQL/Supabase validation | Project Owner | Pinned runtime, repeatable clean migration replay, catalog/grant/RLS/RPC checks, independent-account and concurrency evidence | Treating migrations/schema/security as deployable |
| DB-01–DB-26 physical proof | Project Owner | PostgreSQL-valid constraints, reviewed RPC/transaction contracts, RLS/grants and runtime evidence | DB/migration readiness |
| D-05 privacy/legal | Project Owner must obtain an authoritative policy decision where applicable | Approved retention/deletion/legal-hold/backup propagation and legal-basis matrix; no periods inferred | Deletion/retention-sensitive activation and production release |
| D-07 operations | Project Owner | Workload-backed numeric SLO, availability, RPO/RTO and restore evidence | Production operations commitment |
| D-09 email | Project Owner | Selected provider/account/domain/sender/secrets/rate limits and delivery test | Production invitation email |
| D-10 capacity | Project Owner | Workload assumptions and capacity evidence | Production rollout |
| Profile and measurement catalogues | Project Owner | Approved field allowlists and supported type/unit/precision catalogue | Related data-entry and persistence slices |

Where a gate requires access, approval or evidence not currently available, the affected slice remains blocked. The owner may continue with independent, non-dependent work; the gate must not be bypassed or represented as complete.

### Verification semantics
- All test catalogue entries remain **Designed — not run** unless a future execution artifact proves otherwise.
- REQ-060–REQ-233 and NFR-001–NFR-013 are requirement-level verification obligations, not standalone passing tests.
- Media-specific verification is Deferred — future scope under PD-UX-03; existing user-backup Storage regression remains separate.
- Static documentation QA does not prove PostgreSQL validity, Supabase parity, RLS, concurrency, performance, accessibility or release readiness.

### Readiness decision
**READY FOR IMPLEMENTATION PLANNING — SINGLE-OWNER MODEL.** The package is prepared for the Project Owner to complete self-review, estimate and sequence bounded work. It is not yet a blanket authorization for every implementation slice, not migration readiness and not release readiness. After self-review, a bounded slice may be marked READY FOR IMPLEMENTATION only when its requirements, dependencies, acceptance criteria and slice-specific gates are satisfied. **READY FOR MIGRATION** requires the database/Supabase evidence above. **READY FOR RELEASE** additionally requires applicable privacy, email, operational, capacity and test evidence.

**Authorization boundary:** this PR remains documentation-only. No application code, executable migration, remote Supabase mutation, runtime test, merge or Draft-state change is included.


## 24. Self-review findings and first-slice disposition (2026-12-18)

### Review scope
The self-review covered all 18 changed files in PR #347, with detailed cross-checks across the product baseline, P2 data/security, P3 backend contracts, P4 journeys, P5 task breakdown, M0/M1 repository evidence, traceability, verification and SQL review drafts.

### Blocking finding: PD-UX-01 is not representable in the current SQL draft
- PD-UX-01 requires invitation-first onboarding. Coach starts from an owned Customer and invites an email; the accepting authenticated user reuses an AthleteProfile already linked to that Auth user or has one created atomically during acceptance.
- The current `coach_customer_athlete_mappings` DDL requires non-null `athlete_profile_id`.
- The current invitation DDL also requires `athlete_profile_id` and a composite FK to that mapping.
- Therefore the current draft cannot persist a first-time invitation before an AthleteProfile exists, without violating the adopted onboarding rule or inventing a profile-discovery/creation flow.
- P4's earlier COACH-01 text also described selecting/creating an AthleteProfile before invitation. That journey has been corrected to invite-first; the adopted P4 §23 remains authoritative.
- P3's earlier mapping command accepted a Coach-supplied AthleteProfile ID. It has been corrected to state that profile resolution and mapping binding are acceptance-side effects, while the pending-invitation persistence contract remains unresolved.
- P5 CA-04 has been corrected: it now covers invite-first mapping lifecycle and pending-invitation identity binding, not privacy-safe profile discovery.

### Approved product decision — Customer mapping created only on verified acceptance (PD-UX-05, 2026-12-18)

The Project Owner approved creating the explicit Customer→AthleteProfile mapping only inside successful verified invitation acceptance. Sending a Pending invitation creates no mapping row, including no unbound/provisional mapping. The Pending invitation is anchored to the immutable Coach-owned Customer context. After token, expiry, verified Auth email and Customer ownership/state checks, acceptance resolves/reuses or creates the AthleteProfile and creates the mapping as part of the same transaction that activates the relationship and transitions invitations. Option B (provisional mapping at invitation time) is rejected.

This approves the product lifecycle, not the physical table/column/FK design. Mapping archive/reactivation/cardinality, invitation persistence, transaction lock order and active-relationship conflict handling remain open.

### Approved product decision — competing invitation correlation (2026-12-18)

The Project Owner approved treating Pending invitations with the same normalized recipient email as competing invitations until acceptance. Canonical comparison is case-insensitive `lower(trim(email))`; provider-specific alias folding is prohibited. The issued recipient is immutable. A successful acceptance invalidates all other Pending invitations with the same normalized email atomically. Email is only a temporary invitation-correlation key; the Auth user ID and linked AthleteProfile remain the identity anchor after acceptance. An Auth email change before acceptance requires revoking/reissuing the invitation; later email changes do not alter an established mapping. Different-address invitations are not assumed to belong to the same person.

The product rule is adopted. Supabase Auth normalization compatibility, physical persistence, mapping lifecycle, active-relationship conflict behavior and lock/uniqueness strategy remain design/validation work; no SQL schema or implementation is approved by this decision.

### Required design resolution — no implementation assumption
Before CA-03/CA-04 can be marked design-complete, the Project Owner must approve a coherent contract for:
1. What immutable Coach-owned Customer context a Pending invitation stores before AthleteProfile exists.
2. How the Pending invitation stores the immutable Coach-owned Customer context without a mapping/Profile FK, and how acceptance creates the mapping atomically.
3. How a verified acceptance binds the resolved/reused-or-created AthleteProfile to the Customer and invitation atomically.
4. How the approved same-normalized-email Pending invitation group is serialized and invalidated atomically, including independent-session races; different-address invitations must not be assumed to share identity.
5. Which uniqueness constraints and lock order serialize invitation creation, acceptance, mapping binding and concurrent acceptance without exposing profile existence.
6. How archived mapping reactivation and the one-active-mapping-per-Coach/Athlete rule behave under the revised lifecycle.

A candidate direction to evaluate is to persist the pending invitation against the Coach-owned Customer context without requiring an AthleteProfile ID, then bind the profile/mapping during verified acceptance. This is a design option, not an adopted decision. It must be validated against competing invitations, uniqueness, lock ordering and privacy before the SQL/RPC drafts are changed.

### First-slice disposition
The first candidate remains **Identity and explicit Customer mapping foundation**, limited to CA-01–CA-04:
- CA-01: remote Supabase schema/migration/grant/RLS/function/Storage inventory and drift report.
- CA-02: pinned disposable PostgreSQL/Supabase environment and repeatable reset/clean migration baseline.
- CA-03: AthleteProfile identity and Auth-link invariants.
- CA-04: invite-first Customer mapping and pending-invitation identity-binding contract.

CA-01 and CA-02 are evidence gates, not implementation tasks. CA-03 and CA-04 are design-finalization tasks. No application or migration implementation is part of this preparation slice.

### Current first-slice status
**BLOCKED — REMAINING DESIGN RECONCILIATION AND ENVIRONMENT EVIDENCE REQUIRED.** The same-normalized-email competing-invitation rule is approved, but the current SQL schema draft must not be used as the basis for executable migrations. Pending-invitation physical persistence, mapping archive/reactivation/cardinality, active-relationship conflict behavior and deterministic lock order remain open. Remote Supabase parity and disposable DB runtime are not verified; no database tests have run. The first implementation slice can be reconsidered only after CA-03/CA-04 design closure and CA-01/CA-02 evidence.

### Self-review outcome
The documentation package is suitable for continued implementation planning, but the first identity/mapping slice is not yet READY FOR IMPLEMENTATION. No requirements or product decisions have been changed by this review. No implementation, migration, remote Supabase mutation or test execution was performed.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.

**Readiness effect:** PD-UX-06 closes this product decision only. CA-03/CA-04 technical design, schema, concurrency and runtime evidence gates remain open.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.

**Readiness effect:** PD-UX-07 closes this product rule only. CA-03/CA-04 schema, transaction, lock-order and runtime concurrency evidence remain open.



## 9. Status update — CA-03/CA-04 design closure (2026-12-18)

**Logical design:** COMPLETE for implementation planning. The authoritative contract is **docs/coach-athlete-ca03-ca04-implementation-contract.md**. It closes the invite-first Pending invitation representation, Customer validation order, mapping reuse/reactivation/cardinality, PD-UX-06/07 outcomes, concurrency/lock order, idempotency, privacy and verification design.

**Implementation readiness:** NOT YET GRANTED. CA-01 remote Supabase inventory, CA-02 pinned disposable PostgreSQL/Supabase runtime, Supabase Auth canonicalization proof and the applicable D-05/D-07/D-09/D-10 evidence gates remain outstanding. The existing SQL remains a non-executable review draft. No runtime tests are claimed as passed. No implementation, executable migration or remote mutation has been performed or authorized.


## Historical addendum — CA-03/CA-04 design closure (2026-12-18)

**Logical design:** COMPLETE for implementation planning. The authoritative contract is **docs/coach-athlete-ca03-ca04-implementation-contract.md**. It closes the invite-first Pending invitation representation, Customer validation order, mapping reuse/reactivation/cardinality, PD-UX-06/07 outcomes, concurrency/lock order, idempotency, privacy and verification design.

**Implementation readiness:** NOT YET GRANTED. CA-01 remote Supabase inventory, CA-02 pinned disposable PostgreSQL/Supabase runtime, Supabase Auth canonicalization proof and applicable D-05/D-07/D-09/D-10 evidence gates remain outstanding. Existing SQL remains a non-executable review draft. No runtime tests are claimed as passed. No implementation, executable migration or remote mutation has been performed or authorized.


## 10. CA-01/CA-02 evidence update (2026-12-18)

Repository-side preliminary inventory is complete and documented in **docs/coach-athlete-ca01-ca02-environment-readiness.md**. Findings: seven tracked Supabase migrations; one commented/manual RLS SQL checklist; eight Edge Function directories; project reference in config matches the env URL; no Supabase CLI/PostgreSQL version pin, local DB runtime manifest, reproducible reset procedure, automated migration replay or independent-session concurrency harness was found in the inspected repository.

**CA-01: OPEN — remote evidence unavailable.** Supabase is not connected. Remote applied migration history, catalog, grants, RLS, functions, Storage and drift remain uninspected.

**CA-02: OPEN — runtime evidence unavailable.** No disposable pinned runtime or clean migration replay is evidenced.

Important schema finding: `coach_entities` uses composite PK `(user_id,type,id)`, soft-delete flag, and owner-authorized hard DELETE. PD-UX-06 requires Pending invitation context to survive hard Customer deletion; no cascading invitation FK is acceptable.

A README architecture statement conflicts with migrations/AGENTS. This remains an explicit documentation decision, not an inferred product/architecture change. No database or production mutation has been performed.


## 25. CA-01 remote Supabase inventory — 2026-12-18

This section supersedes earlier statements in this document that remote Supabase access was unavailable or that CA-01 had not yet been inspected.

The Project Owner confirmed project ref `owtkzvphhapjdfibmebl` as the PowerCoach Studio target. Supabase reports display name `gym-blog`, region `eu-central-1`, PostgreSQL 17.6.1.063 and status `ACTIVE_HEALTHY`.

A read-only remote inventory has been completed and recorded in **docs/coach-athlete-ca01-ca02-environment-readiness.md**. Key findings:
- Remote migration history has six entries versus seven tracked migration files. `access_waitlist` exists remotely without a corresponding migration-history record. `coach_entities_customer_maximal` has a remote version timestamp different from the tracked file.
- JSONB `coach_entities` and populated normalized Coach tables coexist. Aggregate counts show data in both surfaces; source-of-truth, provenance and identity reconciliation are not established.
- Supabase Security Advisor reports three Critical RLS-disabled public tables: `custom_exercises` (60 rows), `audit_events` (0) and `idempotency_records` (0). Both anon and authenticated roles have broad SQL privileges on these tables. No row contents were read and no remediation was performed.
- Supabase reports a SECURITY DEFINER RPC exposure warning for `public.handle_new_user()`, two Auth security warnings, RLS policy performance warnings and index findings.
- The private `user-backups` bucket and owner-folder policies are present. Seven active Edge Functions were inventoried; no Coach–Athlete invitation/acceptance functions or normalized Coach–Athlete tables were observed.

**CA-01: OPEN — remote inventory performed, parity not established.** Migration ledger, object provenance, overlapping persistence models and Critical security findings remain unresolved.

**CA-02: OPEN.** No pinned local Supabase CLI/PostgreSQL runtime, reset procedure, clean migration replay or executable RLS/concurrency suite has been evidenced. Remote PostgreSQL major 17 is known but is not a local runtime validation.

All remote inspection was read-only. No DDL/DML, migration apply, database branch creation, project/Auth/Storage setting change, Edge Function deployment, production data mutation or application implementation occurred. The three Critical findings require a separate explicitly authorized remediation scope. PR #347 remains Open, Draft and unmerged.


## 26. Critical RLS remediation preparation — 2026-12-18

The implementation contract for the three Supabase Security Advisor Critical findings is recorded in **docs/supabase-critical-rls-remediation-plan.md**.

Target access model:
- `public.custom_exercises`: authenticated owner-scoped CRUD only; anonymous access removed; preserve service-role access and all existing rows/constraints.
- `public.audit_events` and `public.idempotency_records`: server-only; no anon/authenticated table privileges or client policies; preserve trusted service-role/database-owner access.
- All three tables have RLS enabled. No data migration, table deletion or change to `coach_entities` is part of the remediation.

The current Flutter custom-exercise data path writes to `public.coach_entities`, not normalized `public.custom_exercises`. No current repository call sites for `audit_events` or `idempotency_records` were found in the inspected source/Edge Functions. External consumers remain unverified and are a deployment precondition.

**Remediation design: READY FOR IMPLEMENTATION IN A PINNED DISPOSABLE ENVIRONMENT.** The target grants/policies, migration shape, acceptance criteria, two-user RLS test matrix, data preservation checks and recovery constraints are documented.

**Production apply: BLOCKED.** CA-01 migration-ledger reconciliation, CA-02 disposable runtime and clean replay, external backend consumer confirmation, and explicit production authorization remain mandatory. No migration/test/application code was created or run. No remote setting or data was changed.


## 27. CA-01 / CA-02 closure preparation — 2026-12-18

Two implementation-ready technical runbooks have been added:

1. **`docs/coach-athlete-ca01-migration-ledger-reconciliation-runbook.md`** — exact evidence requirements and safe decision paths for the two migration-ledger discrepancies, including conditional ledger-only repair, provenance requirements and the separate JSONB/normalized persistence investigation.
2. **`docs/coach-athlete-ca02-disposable-runtime-verification-contract.md`** — PostgreSQL 17 disposable runtime, exact CLI pinning procedure, clean replay, pgTAP/RLS/catalog tests, independent-session concurrency harness, CI contract and acceptance criteria.

### Readiness decision

- **CA-01:** inventory and reconciliation procedure complete; remote ledger reconciliation and persistence provenance remain OPEN. No production repair was executed or authorized.
- **CA-02:** environment/test design complete; pinned runtime, reset/replay, executable tests and CI remain OPEN and not run.
- **Critical RLS remediation:** bounded implementation contract remains ready for a pinned disposable environment; external consumer confirmation and all runtime gates remain outstanding.
- **CA-03/CA-04:** logical implementation contract remains complete for implementation planning; physical schema and runtime proof are not certified.

The runbooks deliberately do not invent migration provenance or an exact CLI version. The latter must be selected against current CLI compatibility and pinned identically for local and CI. Historical statements in earlier sections that remote Supabase access was unavailable are superseded by the read-only inventory in §25 and its follow-up evidence sections.

**Overall status:** the remaining CA-01/CA-02 preparation and handover design is now documented. The project is not yet fully READY FOR IMPLEMENTATION because remote parity, disposable runtime proof, Auth behavior, external-consumer confirmation and the D-05/D-07/D-09/D-10 evidence gates remain unresolved. No application code, executable migration, test harness, CI workflow or remote database change was created or run.


## 28. CA-01 migration provenance investigation — 2026-12-18

A further read-only reconciliation inspected all remote migration history rows, their stored SQL statements and the exact catalog state for the two previously identified discrepancies.

### Evidence and repository changes

- `coach_entities_customer_maximal`: remote ledger row `20261020122505`, created by `a non-null creator identity`, stores the same operative DDL as the tracked migration. The remote CHECK constraint matches. Git history places the source commit 12 seconds before the remote ledger timestamp. The tracked migration file was renamed to `20261020122505_coach_entities_customer_maximal.sql` without changing its SQL body. The data-catalog and shared Dart row-contract references were aligned.
- `access_waitlist`: the tracked migration and feature origin are present in commit `6bab414ed257f525367fd299c008b5e67a2408f3`. The complete remote migration history contains no corresponding version or stored SQL statement. The live table's columns, generated normalization expression, constraints, indexes, RLS state, lack of policies and client ACL match the migration's intended post-state. The exact execution channel remains unknown.

### Decision boundary

The waitlist SQL must not be replayed against production. The only candidate repair is a ledger-only mark-as-applied for `20261012120000`, after exact CLI behavior is proven in the CA-02 disposable environment and after separate explicit Project Owner authorization. The alternative is to accept and document the missing history row as a permanent historical exception.

The customer-maximal filename alignment is a repository-only correction; no remote migration history or schema was changed. JSONB/normalized persistence provenance and Critical RLS remediation remain independent open gates.

**CA-01 remains OPEN.** Migration identity for customerMaximal is reconciled; waitlist ledger disposition and persistence-provenance scope remain open. No remote mutation, migration replay, DDL/DML, push, reset or deployment was performed. PR #347 remains Draft, open and unmerged.


## 29. CA-02 current CLI and repair-command preflight — 2026-12-18

Official Supabase release and CLI documentation were checked to replace the earlier unspecified-version assumption.

- Supabase CLI v3.7.0 (stable, released 2026-12-17) is the candidate pin. The v3.8.0 beta and v4.0.0 prerelease are not selected.
- PostgreSQL 17 remains the target major.
- The repository currently tracks supabase/config.toml and has no [inbucket] section. Current Supabase docs confirm existing TOML configs remain supported in CLI v3; config.jsonc is the default for newer init commands, not a required migration. Validate the existing file with the pinned CLI before adoption.
- CLI v3 changed command target defaults. Reset/replay/test operations must be explicitly local and guarded by a loopback target check. Do not use linked/remote reset or production credentials.
- Official migration-repair documentation confirms that marking a version applied inserts a migration-history row without executing migration SQL. It describes remote history repair and requires a linked project. The exact v3.7.0 help/target semantics are not yet verified.
- If migration repair cannot target a local database, local synthetic-ledger tests can prove the row-only state transition, but command-level validation requires a separately approved throwaway hosted project. No project/branch creation or cost is authorized.

Updated artifact: **docs/coach-athlete-ca02-disposable-runtime-verification-contract.md §12**.

**CA-02 remains OPEN.** No CLI/runtime/config/test implementation or execution was performed. No Supabase project or branch was created and no remote mutation occurred.


## 30. CA-02 execution-host limitation and next prerequisite — 2026-12-18

The CA-02 specification was checked against current official Supabase CLI documentation. A preflight of the available execution host found no `supabase` executable, no Docker CLI/daemon and no mounted repository working tree. Therefore a local Supabase stack could not be started and no replay/test was attempted.

The current CLI reference confirms:
- `supabase db reset` resets/replays the local database;
- `supabase migration repair [version] --status applied` inserts a migration-history record without replaying SQL, but is documented as remote history repair requiring a linked project;
- `supabase migration list` compares local migration timestamps with remote history.

The candidate waitlist command `supabase migration repair 20261012120000 --status applied` has not been executed. It must not be run against production without separate explicit authorization. A local synthetic SQL fixture can test ledger-only state transition semantics but cannot validate the CLI's hosted-target behavior. End-to-end command validation would require a separately approved throwaway hosted Supabase project and cost/target review.

**CA-02 remains OPEN.** The runtime/test contract is complete; runtime evidence is unavailable in this execution host. No config, migration, test, workflow, project or branch was created. No production mutation occurred.

## 31. CA-02 constrained-environment disposition — 2026-12-18

The Project Owner confirmed that neither a Docker-capable development host with a repository checkout nor a disposable hosted Supabase project/branch is available. The preparation plan has therefore been adjusted; neither facility is treated as a prerequisite to completing the documentation handover.

**CA-02: PREPARATION COMPLETE — RUNTIME VERIFICATION DEFERRED TO AN AUTHORIZED IMPLEMENTATION ENVIRONMENT.**

- The runtime, migration replay, catalog, RLS, Coach–Athlete and independent-session concurrency verification contract is documented in `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md`.
- Runtime verification remains **Not run / Blocked**. No PostgreSQL replay, pgTAP, RLS or concurrency test is claimed as passed.
- Implementation planning may proceed using the documented contract. Database changes must not be accepted as verified or released until the mandatory runtime suites have been executed in a suitable authorized environment and evidence retained.
- Supabase CLI v3.7.0 remains a candidate only; it is not installed or adopted. No Docker/Supabase runtime, config, migration, test harness, CI workflow or hosted project/branch was created.
- The production `access_waitlist` ledger discrepancy remains a separate CA-01 decision. Neither historical exception nor ledger-only production repair is selected; no repair command may be run without separate explicit authorization.

This supersedes earlier status wording that treated obtaining a Docker host or disposable hosted project as the next prerequisite for completing preparation. It does not supersede the runtime evidence requirement for database change acceptance.

No application implementation, migration, test execution, infrastructure creation or remote Supabase mutation occurred.

## 32. Project Owner decision — accept `access_waitlist` ledger gap as historical exception — 2026-12-18

The Project Owner explicitly approved accepting the missing remote migration-history row for `20261012120000_access_waitlist` as a documented historical exception.

**Decision outcome:**
- The remote table's inspected catalog matches the tracked migration's intended post-state, but no matching remote ledger row or stored SQL exists; the original execution channel remains unknown.
- The discrepancy is now **closed by accepted historical exception for the bounded Coach–Athlete preparation scope**. This is not exact ledger parity and does not establish migration provenance.
- No `supabase migration repair`, `db push`, SQL replay, DDL/DML or other production mutation is authorized or required by this decision.
- Keep the tracked migration file unchanged as historical source context. Never replay it against production to resolve the ledger gap.
- Reopen only if materially new provenance evidence appears and the Project Owner explicitly revises the decision.

**CA-01 status refinement:** the `access_waitlist` ledger disposition is closed. CA-01 as a whole remains open for the independent JSONB-versus-normalized persistence provenance investigation and the Critical RLS/security findings; these are not resolved by accepting the ledger exception.

CA-02 remains **PREPARATION COMPLETE — RUNTIME VERIFICATION NOT RUN / BLOCKED**, with mandatory runtime evidence deferred to an authorized implementation environment. No remote command, migration repair, schema change, production mutation or application implementation occurred.

## 33. CA-01 repository consumer review — 2026-12-18

A repository-side review narrowed the JSONB-versus-normalized persistence question.

- The tracked architecture (`AGENTS.md`, `docs/data-catalog.md`) identifies `public.coach_entities` as cloud source of truth and Drift as cache.
- `CoachEntitiesRemote` targets `coach_entities`; `OfflineRepositorySupport` performs remote-first upserts and cache replacement.
- The inspected Customer, measurement, maximal, workout-plan, note and custom-exercise repositories use this path.
- The seven tracked SQL migrations do not define the remote normalized tables `customers`, `workout_plans`, `customer_measurements`, `customer_exercise_records` or `custom_exercises`.

This confirms the current inspected Flutter persistence path, but it does not identify deployed Edge Function, SQL/job, BI, legacy-client or third-party consumers of the normalized tables, nor establish row equivalence or provenance.

**Required boundary:** preserve both persistence surfaces; do not delete, consolidate or migrate data; do not change normalized-table grants/RLS until external consumers and the required role matrix are confirmed. The three Critical RLS findings remain open pending consumer analysis and executable security evidence.

**CA-01 remains partially open:** the `access_waitlist` ledger discrepancy is closed by accepted historical exception; normalized persistence provenance and Critical RLS/security disposition remain open. No remote query or mutation was performed for this repository-side review.

## 34. Current RTI readiness decision — 2026-12-18

This is the current authoritative readiness summary and supersedes older status statements in this file where they conflict with the latest CA-01/CA-02 and CA-03/CA-04 evidence.

### First slice: Identity and explicit Customer mapping foundation

| Readiness dimension | Status | Current evidence / boundary |
|---|---|---|
| Product decisions | Ready | PD-UX-01–PD-UX-07 approved |
| Logical design | Ready | CA-03/CA-04 normative contract complete |
| CA-01 waitlist ledger | Closed by accepted exception | Project Owner decision recorded; no repair/replay |
| CA-01 Flutter persistence path | Confirmed | Inspected repositories use `coach_entities`; Drift is cache |
| CA-01 normalized external consumers/provenance | Open, isolated | Preserve normalized tables; no data or ACL/RLS mutation |
| CA-02 runtime design | Complete | Replay, catalog, RLS, concurrency and evidence contract documented |
| CA-02 runtime execution | Not run / Blocked | No Docker-capable checkout environment or disposable hosted target |
| Physical DDL/RPC/grants | Proposal prepared; not final | `docs/coach-athlete-ca03-ca04-physical-design-proposal.md` is review-only; existing SQL draft remains incompatible/non-executable |
| Auth email canonicalization proof | Not run | Required before enabling invitation acceptance |
| Migration readiness | Blocked | No clean replay or PostgreSQL/RLS/concurrency evidence |
| Release readiness | Blocked | Applicable Critical RLS, D-05/D-07/D-09/D-10 gates remain |

### Decision

**Ready for implementation planning and detailed physical-design work. Not yet RTI for database implementation.**

The project constraints do not permit us to manufacture runtime evidence. Continue closing documentation and physical-design gaps, but do not claim a migration, RLS policy, RPC or concurrency contract as validated until the required execution evidence exists.

The first slice is explicitly bounded: AthleteProfile identity shell only; no profile personal attributes, CoachProfile persistence, normalized legacy-table changes, media, goals, measurements, calendar, export or deletion implementation. Existing `coach_entities` and normalized tables remain untouched.

No application implementation, executable migration, test execution, infrastructure creation or remote Supabase mutation was performed.

### Physical-design preparation artifact

Added **`docs/coach-athlete-ca03-ca04-physical-design-proposal.md`** as a non-executable physical design proposal for the first identity/mapping slice. It covers the identity shell, Customer mapping, invite-first invitation, relationship, blocks, constraints, RPCs, RLS/grants, migration order and PHY-01–PHY-08 open technical gates. It does not replace the normative logical contract or certify PostgreSQL/Auth behavior. The old SQL draft remains non-executable and is not a migration baseline.

## 35. CA-02 GitHub Actions execution route identified — 2026-12-18

This section supersedes earlier wording that CA-02 runtime execution is blocked because no local Docker host or disposable hosted Supabase project is available.

**New finding:** the repository is public, GitHub Actions is enabled, and existing workflows already use `ubuntu-latest`. GitHub-hosted standard runners for public repositories are documented as free and unlimited. Supabase officially documents running its local stack and database tests from GitHub Actions. Therefore the project can run an ephemeral local Supabase/PostgreSQL stack in CI without local Docker or a hosted Supabase project.

- **Execution route:** available — GitHub-hosted `ubuntu-latest` runner, local-only Supabase stack.
- **Workflow:** not created; the existing Flutter CI has no database job.
- **Runtime/replay/tests:** not run. No PostgreSQL, RLS, pgTAP or concurrency result is claimed as passed.
- **Next implementation prerequisite:** separately authorize creation of a dedicated database-verification workflow, CLI pin, executable test suites and independent-session concurrency harness.
- **Safety:** no `supabase link`, remote flags, production secrets, hosted project, migration repair or production mutation. The accepted `access_waitlist` exception means no hosted repair test is required.

**CA-02 status:** PREPARATION COMPLETE — GITHUB ACTIONS EXECUTION ROUTE DOCUMENTED; RUNTIME VERIFICATION NOT RUN. The infrastructure availability issue is resolved for planning; execution remains pending CI/test-infrastructure implementation and evidence.

References are recorded in `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md` §15. No workflow or test infrastructure was created by this documentation update.

## 36. RTI closure assessment and remaining work — 2026-12-18

This section is the latest consolidated readiness assessment. It supersedes earlier CA-01/CA-02 readiness wording where the same topic is described differently. It does not authorize application implementation, executable migration creation, CI/test implementation, or remote Supabase mutation.

### 36.1 Decisions and evidence now closed for the bounded identity/mapping slice

- **CA-01 / `access_waitlist`: closed by accepted historical exception.** The missing remote ledger row `20261012120000` is retained as a known historical exception. Exact ledger parity and original execution provenance are not claimed. No `migration repair`, `db push`, SQL replay or production mutation is permitted under this decision.
- **CA-01 / Customer source used by the current Flutter repository:** the inspected application path uses `public.coach_entities` as cloud source of truth and Drift as cache. The bounded slice must use this Customer source and preserve the normalized tables.
- **CA-03/CA-04 logical contract:** complete. PD-UX-01–PD-UX-07, invite-first persistence, acceptance-time profile/mapping resolution, Customer ownership revalidation, mapping lifecycle/cardinality, relationship conflict outcomes, transaction ordering, idempotency, privacy and verification cases are specified in the normative contract.
- **CA-02 execution route:** available through an ephemeral GitHub Actions `ubuntu-latest` runner with a local-only Supabase stack. The absence of local Docker or a hosted disposable Supabase project is no longer an infrastructure blocker.

### 36.2 Readiness classification — do not conflate the gates

| Dimension | Current status | Meaning |
|---|---|---|
| Product and logical behavior | Complete | No open product behavior remains in the CA-03/CA-04 lifecycle contract |
| CA-01 waitlist ledger disposition | Closed by accepted exception | No remote repair/replay; exact ledger parity is not claimed |
| CA-01 normalized-table provenance/external consumers | Open, isolated | Preserve normalized tables; no reads, writes, data movement or ACL/RLS changes in this slice |
| CA-02 runtime/test design | Complete | GitHub Actions local-runtime route and verification contract are documented |
| CA-02 runtime execution | Not run | Dedicated workflow, CLI pin, migration replay, pgTAP/catalog/RLS and independent-session concurrency suites do not yet exist or have not run |
| Physical design | Incomplete | PHY-01–PHY-08 remain to be resolved in the physical proposal |
| Database migration acceptance | Blocked | Requires physical design, clean replay, Auth compatibility, catalog, grants/RLS and concurrency evidence |
| Production activation/release | Blocked by applicable gates | D-05/D-07/D-09/D-10 and security/operational evidence apply to the affected capabilities |

The CA-01 normalized-table investigation is not a dependency for the first slice provided the non-interference boundary is maintained. CA-02 runtime execution is not evidence that can be fabricated during documentation preparation; it is a mandatory precondition for accepting or deploying database changes. D-05/D-07/D-09/D-10 are not blanket blockers for unrelated implementation work, but they remain mandatory before the affected deletion, operational, email or rollout capabilities are activated.

### 36.3 Physical-design closure backlog

The current physical proposal is a useful design baseline but is not yet a complete implementation contract. Close the following items without changing approved product behavior:

| Gate | Required design output | Evidence / dependency | Blocks |
|---|---|---|---|
| PHY-01 — Auth deletion lifecycle | Explicit Auth-user FK/delete disposition and behavior for deletion/recreation; preserve identity history without silently unlinking/deleting it | D-05 policy boundary and documented account-deletion behavior | Final AthleteProfile DDL |
| PHY-02 — Auth email verification | Exact server-side Auth fields and comparison source; retain the approved `lower(trim(email))` rule and exclude provider alias folding | Pinned local Supabase Auth runtime verification | Enabling verified invitation acceptance |
| PHY-03 — advisory locks | Exact namespace/key encoding and PostgreSQL lock function; collision behavior and lock acquisition contract | Deterministic independent-session race tests | Final RPC/concurrency contract |
| PHY-04 — invitation state constraints | Complete status/timestamp/reason truth table translated into CHECK constraints | Logical state-transition contract and PostgreSQL constraint tests | Final invitation DDL |
| PHY-05 — function security | Exact function owner, SECURITY INVOKER/DEFINER posture, fixed `search_path`, PUBLIC revocation and role-specific EXECUTE grants | Least-privilege role matrix and anon/two-user/worker tests | Final RPC/grants package |
| PHY-06 — Customer deletion race | Exact interaction with current `coach_entities` soft-delete/hard-delete operations; guarantee Pending invitation survives and acceptance invalidates atomically | Repository call-site/migration inspection plus transaction/concurrency design | Final Customer-reference and acceptance DDL/RPC |
| PHY-07 — relational constraints | Exact PK/FK/unique/partial-index definitions and dependency order for mapping/relationship integrity | Existing schema inventory and duplicate/conflict assumptions | Final relational DDL |
| PHY-08 — audit/outbox/idempotency | Exact minimal columns, payload, uniqueness, transaction participation and retention boundary; do not invent retention duration | Existing audit/idempotency structures, approved privacy boundary and current contract | Final transactional RPC package |

For each gate, the physical proposal must state: selected design, alternatives rejected and rationale, exact schema/function contract, linked requirements, migration order, rollback/roll-forward approach, and verification IDs. If a decision depends on an external legal/operational policy, keep only the affected behavior gated; do not invent that policy or broaden the blocker to unrelated work.

### 36.4 RTI completion sequence

1. Inspect the current repository implementation and migration history for Customer soft-delete/hard-delete behavior, Auth linkage conventions, audit/idempotency/outbox structures and existing function roles. Record exact file/migration references.
2. Resolve PHY-01 and any other policy-dependent item through the existing approved boundary; if D-05 does not authorize a deletion behavior, explicitly exclude account deletion/recovery from the first slice and record the precise FK/identity consequence as a blocker rather than guessing.
3. Complete the physical proposal with exact tables, columns, constraints, indexes, RPC signatures/inputs/outputs, lock-key derivation, transaction effects, RLS/grants and function ownership.
4. Reconcile every physical element to BASE/PD-UX requirements and the CA-03/CA-04 verification catalogue. Resolve contradictory historical drafts by marking the authoritative contract and superseded artifacts clearly.
5. Produce a bounded implementation backlog for the identity/mapping foundation with task dependencies, test IDs, acceptance criteria, explicit non-goals and stop conditions. Keep migration/runtime verification as explicit gates before database-change acceptance.
6. Complete the Project Owner's PR-diff self-review and task-level estimate using actual repository touchpoints. Do not fabricate estimates or mark the self-review complete on the owner's behalf.
7. Only then change the bounded slice status to **READY FOR IMPLEMENTATION**. Keep **READY FOR MIGRATION** and **READY FOR RELEASE** separate and blocked until their evidence gates pass.

### 36.5 Current decision

**Current state: READY FOR IMPLEMENTATION PLANNING; NOT YET RTI FOR THE BOUNDED DATABASE IDENTITY/MAPPING SLICE.**

The accepted `access_waitlist` exception removes one CA-01 decision blocker. It does not close PHY-01–PHY-08, create the CA-02 workflow, validate Supabase Auth behavior, or prove PostgreSQL/RLS/concurrency correctness. The next preparation work is physical-design closure and a task-level handover; no application implementation, migration, test harness, CI workflow or remote database change is part of this preparation update.

## 37. Bounded identity/mapping RTI package — final preparation reconciliation — 2026-12-18

This section supersedes §36 and earlier status statements only where they conflict with the current bounded RTI package. It does not claim runtime evidence or authorize implementation.

### 37.1 Deliverables completed in documentation

- CA-01 `access_waitlist` gap accepted as a historical exception for this bounded slice. No ledger repair, migration replay or production mutation is permitted.
- CA-03/CA-04 logical contract remains normative and complete.
- CA-03/CA-04 physical decisions PHY-01–PHY-09 are now specified in `docs/coach-athlete-ca03-ca04-physical-design-proposal.md` §11 and the detailed implementation package, including Athlete block history and shared pair-lock behavior.
- New authoritative task handover: `docs/coach-athlete-ca03-ca04-rti-implementation-package.md`. It defines scope/non-goals, physical persistence, Auth and Customer locking, advisory locks, RPC contracts, RLS/grants, migration order, RTI-01–RTI-10 backlog, acceptance criteria and Cursor instructions.
- First-slice and P5 handover documents now point to this package and distinguish implementation readiness from migration/release readiness.

### 37.2 Bounded-slice status

| Dimension | Status | Disposition |
|---|---|---|
| Product decisions PD-UX-01–08 | Complete | PD-UX-08 adopts acceptance-time block enforcement where identity is unknown; no email-based profile lookup |
| CA-01 ledger disposition | Closed by accepted exception | Exact remote ledger parity is not claimed; no repair/replay |
| CA-01 Customer source boundary | Complete for this slice | Use current `coach_entities` key; preserve normalized tables and their ACL/RLS |
| CA-01 normalized provenance | Open, separate | No dependency while this slice does not touch those tables |
| CA-03/CA-04 logical design | Complete | Normative contract |
| CA-03/CA-04 physical design | Specified | Owner review pending; PostgreSQL/Auth/Vault/block-lock proof remains runtime work |
| Task-level implementation handover | Complete | RTI-01–RTI-10 in the RTI package |
| CA-02 runtime and tests | Not run | Required before DB change acceptance/deployment |
| Project Owner self-review | Pending | Cannot be completed or attested by the assistant |
| Migration readiness | Blocked | CA-02, Auth, Vault/pgcrypto, RLS/grants and concurrency evidence required |
| Release readiness | Blocked | Applicable D-05/D-07/D-09/D-10 and security/operational gates |

### 37.3 Explicit physical decisions now proposed for owner acceptance

- AthleteProfile Auth link is NOT NULL and UNIQUE with `ON DELETE RESTRICT`; account deletion/recreation is excluded and remains D-05 gated.
- Current verified email is read server-side from `auth.users`; comparison remains exactly `lower(btrim(email))`.
- Recipient/Auth coordination uses transaction advisory locks with namespaced `hashtextextended` keys.
- Customer locking during acceptance uses the invitation's immutable inviting Coach ID, not the accepting Athlete's `auth.uid()`; owner hard DELETE/soft-delete UPDATE serialize on the same row.
- Dedicated Coach–Athlete audit/idempotency/outbox tables are used; existing Critical RLS tables are not reused.
- Delivery token is stored only as encrypted server-only outbox material, never plaintext; Vault/pgcrypto behavior must be verified before activation.
- Dedicated NOLOGIN function-owner role, FORCE RLS, narrow SECURITY DEFINER helpers/RPCs, fixed search_path and explicit grants form the target security boundary.

These are technical design recommendations, not claims of runtime validation. Project Owner acceptance is required before implementation. PD-UX-08 block action requires an already-existing AthleteProfile linked to `auth.uid()`; it must not create a profile before acceptance. Invitation create/accept activation remains gated on block history, shared pair-lock enforcement and all required runtime/security evidence.

### 37.4 Final readiness decision

**Historical status superseded by §38:** the Project Owner has now approved physical design §§3–10 and the RTI-01–RTI-10 task plan. Full PR-diff self-review and task-level estimates remain pending, so the slice is not yet labelled READY FOR IMPLEMENTATION. Database changes remain blocked from acceptance/deployment until CA-02 and all applicable runtime proof obligations pass.

No application code, executable migration, test harness, CI workflow, remote Supabase change, production mutation or deployment was created or executed in this preparation work.


## 38. Project Owner approval — physical design and RTI plan — 2026-12-18

The Project Owner explicitly approved the bounded physical design target in RTI package §§3–10 and the RTI-01–RTI-10 task plan.

- **Physical design:** approved for the bounded identity/invite-first mapping/acceptance slice.
- **Task plan:** RTI-01–RTI-10 approved as the implementation handover sequence.
- **PD-UX-08:** block-history persistence, block RPC and shared block-pair advisory-lock enforcement remain in scope.
- **MVP exclusions:** unblock, block-list projection, account deletion and downstream capabilities remain excluded unless separately approved.

This approval is not evidence that the full PR diff self-review or repository-touchpoint-based task estimates have been completed. Those owner-controlled steps remain pending. The bounded slice therefore remains **PHYSICAL DESIGN AND RTI PLAN APPROVED — FULL OWNER SELF-REVIEW/ESTIMATION PENDING**; do not mark it READY FOR IMPLEMENTATION until those remaining steps are recorded.

**READY FOR MIGRATION** remains blocked on CA-02 runtime, Auth, Vault/pgcrypto, RLS/grants and independent-session concurrency evidence. **READY FOR RELEASE** remains blocked on applicable D-05/D-07/D-09/D-10 and security/operational gates. No implementation, executable migration, test harness, CI workflow or remote Supabase mutation was authorized or performed.


## 39. Bounded slice RTI decision and estimate baseline — 2026-12-18

The Project Owner confirmed that the full PR #347 diff review is complete and acceptable. Combined with the prior approval of physical design §§3–10 and RTI-01–RTI-10, the owner-controlled RTI review conditions are now satisfied. Initial task estimates have been added to the authoritative RTI package §11.1.

**Bounded-slice status: READY FOR IMPLEMENTATION — CA-03/CA-04 IDENTITY & MAPPING FOUNDATION.**

This status applies only to the bounded implementation scope defined by RTI package §§1–12. It is not a declaration that database changes are migration-ready or that the product is release-ready. CA-02 disposable Supabase/PostgreSQL replay, Auth semantics, Vault/pgcrypto, RLS/grants and independent-session concurrency remain mandatory proof gates before accepting or deploying database changes. D-05/D-07/D-09/D-10 remain gates for their affected capabilities.

### Initial effort estimate

| Task | Estimate |
|---|---:|
| RTI-01 Repository preflight | 1.0–1.5 person-days |
| RTI-02 Migration/runtime harness | 2.5–4.0 |
| RTI-03 Identity, mapping and block schema | 2.0–3.0 |
| RTI-04 Invitation schema | 1.5–2.5 |
| RTI-05 Transactional support schema | 2.0–3.0 |
| RTI-06 RPC security boundary | 3.0–5.0 |
| RTI-07 Invitation and block commands | 4.0–6.0 |
| RTI-08 Verified acceptance and block enforcement | 3.0–5.0 |
| RTI-09 Mapping lifecycle | 1.0–2.0 |
| RTI-10 End-to-end verification and handover | 3.0–5.0 |
| **Base effort** | **23–37.5 person-days** |
| **Planning envelope including 15–20% contingency** | **approximately 27–45 person-days** |

Estimates are initial engineering effort for one experienced engineer, not elapsed calendar commitments. The estimate basis, exact inspected source paths and assumptions are recorded in RTI package §11.1. RTI-01 remains the first execution task and must validate the full set of Customer consumers and any external hard-delete path before implementation details are frozen.

### Repository preflight observation

The inspected Flutter Customer delete path is a soft delete: CustomerRepository delegates to OfflineRepositorySupport.markDeleted, which writes a deleted=true tombstone through CoachEntitiesRemote.softDelete. The tracked coach_entities migration also grants authenticated row-level DELETE under the owner policy, but no Flutter Customer hard-delete call path was found in the inspected repository paths. This distinction is explicitly assigned to RTI-01 for confirmation; it does not change the approved immutable Customer-reference design or authorize modifying existing Customer persistence.

No application implementation, executable migration, test harness, CI workflow, remote Supabase mutation or deployment was performed as part of this estimate update. CA-02 evidence remains Not run.
