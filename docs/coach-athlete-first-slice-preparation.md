# Coach–Athlete — First Slice Preparation: Identity and Customer Mapping

**Status:** Bounded CA-03/CA-04 identity and mapping foundation READY FOR IMPLEMENTATION; see §17 for estimate and gate boundaries  
**Date:** 2026-12-18  
**Branch:** `feature/coach-athlete-schema-draft`  
**PR:** #347 (Draft)  
**Mode:** Product/technical preparation only. No application code, executable migration, remote Supabase mutation or test execution is authorized.

## 1. Purpose

Prepare the first bounded implementation slice without beginning implementation. The candidate is the identity and explicit Coach Customer-to-Athlete foundation because invitations, relationships, publications and execution all depend on a stable identity/mapping contract.

This document does not approve a physical schema or choose an unresolved identity-persistence design.

## 2. Scope and task boundary

| Task | Type | Scope | Exit evidence |
|---|---|---|---|
| CA-01 | Environment evidence gate | Reconcile remote Supabase migration history, schema, grants, RLS, functions and Storage against the repository inventory | Authorized inventory, drift report and disposition of every unexplained difference |
| CA-02 | Environment evidence gate | Establish pinned disposable PostgreSQL/Supabase runtime and repeatable reset/clean baseline | Version-pinned environment, successful health check, clean baseline and documented reset |
| CA-03 | Design finalization | Define AthleteProfile identity and Auth-link invariants | Approved identity lifecycle, nullable/unlinked profile rules, one-profile-per-Auth invariant, deletion/recreation behavior and concurrency contract |
| CA-04 | Design finalization | Define invite-first Customer mapping and pending-invitation identity binding | Approved pending invitation association, acceptance-time profile binding, mapping lifecycle/cardinality, competing-invitation behavior and lock/uniqueness strategy |

CA-01 and CA-02 are not feature implementation. CA-03 and CA-04 are design tasks. CA-05 profile/preferences implementation and all invitation/relationship implementation tasks are outside this first preparation slice.

## 3. Adopted product constraints

- Existing `Customer` remains Coach-owned and is not an authenticated Athlete identity.
- Customer-to-Athlete mapping is explicit; never infer identity from matching email, name or phone.
- PD-UX-01 is invite-first. Coach starts from an owned, non-deleted Customer and sends an invitation.
- Coach must not browse, search, select, create or claim an AthleteProfile.
- The invitee must authenticate and verify the invited email before acceptance.
- Acceptance reuses only an AthleteProfile already linked to the accepting Auth user; otherwise it creates and links one atomically with relationship activation.
- No unlinked historical profile is exposed or auto-merged.
- At most one active Coach relationship per Athlete. Pending invitations with the same normalized recipient email are competing invitations; the first successful acceptance invalidates that same-email Pending set atomically.
- Existing `public.coach_entities` remains unchanged and owner-only.
- No billing, media, offline collaboration writes or changes to existing Coach workflows are included.

## 4. Self-review finding: current identity DDL conflicts with PD-UX-01

The current `docs/sql/coach-athlete-schema-review.sql` draft contains this dependency chain:

1. `coach_customer_athlete_mappings.athlete_profile_id` is NOT NULL.
2. `coach_athlete_invitations` stores a NOT NULL `athlete_profile_id`.
3. The invitation's composite FK requires the mapping row to already reference that AthleteProfile.
4. The relationship also references the same mapping/profile tuple.

This model requires an AthleteProfile and mapping before a Pending invitation can be persisted. That is incompatible with PD-UX-01 for a first-time invitee, whose profile must be created only during verified acceptance.

The issue is structural. It cannot be fixed by changing Flutter screens or by adding a nullable field without reconsidering the aggregate lifecycle, constraints, uniqueness and transaction boundaries.

P4 COACH-01 and P3's mapping contract have been corrected to remove pre-invitation profile selection/creation and caller-supplied AthleteProfile IDs. P5 CA-04 has been reframed around the missing invite-first binding contract. The SQL remains a review draft and is explicitly marked blocked.

## 5. Design questions that must be resolved

The Project Owner must approve one coherent model for all of the following before CA-03/CA-04 close:

1. **Pending invitation target:** Which immutable fields bind a Pending invitation to the Coach-owned Customer context before an AthleteProfile exists?
2. **Mapping creation timing — APPROVED:** create the Customer→AthleteProfile mapping only during successful verified invitation acceptance. Do not create an unbound/provisional mapping when the invitation is sent.
3. **Acceptance transaction:** How are profile reuse/create, mapping binding/creation, relationship activation, invitation consumption, audit and outbox intent committed atomically?
4. **Competing invitations:** How are other Pending invitations for the same eventual AthleteProfile identified when the profile identity is resolved only at acceptance? Is verified recipient email sufficient, and what are the consequences of email changes or multiple pending addresses?
5. **Uniqueness:** How are one active mapping per Coach/Athlete, one pending invitation per Coach/Customer, one active Coach per Athlete and mapping archive/reactivation enforced under the chosen lifecycle?
6. **Lock order:** Which stable coordination key is locked before profile/invitation/mapping/relationship rows, and how are concurrent invitation creation and acceptance serialized?
7. **Privacy:** Do all list, conflict and error responses avoid disclosing whether an unrelated or unlinked AthleteProfile exists?

### 5.1 Approved product decision — normalized-email competing invitations

**Decision approved by the Project Owner on 2026-12-18:** Pending invitations with the same recipient email after the canonicalization rule below are considered competing invitations until acceptance. A successful acceptance resolves or creates the AthleteProfile for the authenticated user and atomically invalidates every other Pending invitation with that same normalized recipient email.

The email is an invitation-correlation key only. It is not a permanent Athlete identity, a profile lookup key, or authorization to link an unlinked historical profile.

Canonicalization baseline:
- Apply trim to the supplied email and compare case-insensitively; the current P2 DB-23 draft expresses this as `lower(trim(email))`.
- Do not fold provider-specific aliases: do not remove plus-tags, remove dots, or infer equivalent addresses.
- Do not change the stored recipient of an issued invitation. The raw delivery address and normalized comparison value are immutable for that invitation.
- Acceptance requires the accepting Auth user's currently verified email to normalize to the invitation's stored normalized recipient.
- If the recipient changes their Auth email before acceptance, the old invitation no longer matches; the Coach must revoke it and issue a new invitation to the new address.
- After acceptance, Auth user ID and the linked AthleteProfile are the identity anchor. Later Auth email changes do not alter the established profile or mapping.
- Invitations sent to different email addresses are not considered competing before acceptance, even if a person may control both addresses. An already-active relationship must still prevent a second relationship if such an invitation is later presented.

The exact Supabase Auth email canonicalization behavior must be confirmed against the pinned environment before implementation. The product comparison rule above remains the intended contract; provider-specific alias equivalence is explicitly excluded.

### 5.2 Remaining design work

The approved product decisions now define both same-normalized-email competing invitations (PD-UX-04) and acceptance-time mapping creation (PD-UX-05). They do not close CA-03/CA-04. The remaining design must still define:
- the immutable Coach-owned Customer context stored by a Pending invitation;
- archive/reactivation semantics and mapping cardinality after acceptance;
- transaction-scoped coordination for the normalized-email key and Auth-user/profile key;
- deterministic row-lock order, unique constraints and rollback behavior;
- behavior when an Active relationship already exists, including stale Pending invitations;
- privacy-safe list/conflict/error projections and the exact invitation replacement rule.

A viable technical direction is to serialize invitation acceptance by normalized recipient key, then by Auth user ID, resolve/create the profile under a unique Auth-user invariant, and invalidate the same-email Pending set in the same transaction. The exact PostgreSQL locking primitive and schema remain subject to CA-01/CA-02 environment evidence and design review.

### 5.3 Approved persistence lifecycle — PD-UX-05 (2026-12-18)

**Decision approved by the Project Owner:** create the Customer→AthleteProfile mapping only during successful verified invitation acceptance. Do not create an unbound/provisional mapping row when the Coach sends an invitation. This is a product lifecycle decision; the exact physical schema and SQL constraints remain technical design work.

| Concern | Option A — mapping at acceptance (recommended) | Option B — unbound mapping at invitation |
|---|---|---|
| Pending invitation target | Coach-owned Customer context + immutable recipient email; no AthleteProfile or mapping required | Invitation references a mapping row whose AthleteProfile is null/unbound |
| Mapping meaning | A mapping always represents an established explicit Customer↔AthleteProfile association | Mapping table also represents a provisional invitation context |
| Abandoned/expired invitation | No orphan mapping; only invitation lifecycle needs cleanup | Unbound mapping rows need archive/delete/expiry semantics |
| Acceptance | Resolve/create profile, create/reuse mapping, activate relationship and bind invitation in one transaction | Bind existing provisional mapping, resolve/create profile and activate relationship |
| Constraints | Invitation uniqueness is per Coach/Customer; mapping uniqueness applies only after acceptance | Requires partial/conditional uniqueness and a second lifecycle for unbound mappings |
| Main trade-off | Mapping and relationship become explicit only after verified acceptance; invitation must retain immutable Customer context | Reuses mapping as the pending aggregate anchor, but couples mapping lifecycle to invitation expiry/revocation |

**Option A is approved. Option B is rejected.** A mapping represents an established identity association, not an unaccepted intention. This avoids unbound mapping rows and prevents invitation expiry/revocation from leaving provisional mapping state. The Pending invitation is instead anchored to the immutable Coach-owned Customer context. The accepted invitation must preserve enough immutable Customer context to create the mapping only after verified acceptance.

Under Option A, the acceptance transaction would conceptually:
1. Verify the invitation token, Pending state, expiry and current verified Auth email.
2. Serialize on the normalized recipient-email key and accepting Auth-user/profile key.
3. Lock and re-read the winning invitation plus all Pending invitations with the same normalized recipient email.
4. Revalidate that the referenced Customer still exists, is a Customer, remains owned by the inviting Coach and is not soft-deleted.
5. Reuse only the AthleteProfile already linked to the Auth user, or create/link exactly one.
6. Create or reuse the explicit mapping for that Coach/Customer/Profile tuple. If the Customer already has a conflicting mapping, fail closed; do not silently reassign it.
7. Enforce the one-active-Coach-per-Athlete invariant, create the relationship, mark the winner Accepted, invalidate same-email competitors and persist audit/outbox intent atomically.

The final physical model may keep accepted mapping/profile references on the invitation with state-dependent constraints, or represent the accepted association through a separate relationship record. This must be decided from the complete FK/uniqueness dependency map; simply making the current `athlete_profile_id` nullable is not a sufficient design.

**Open behavior requiring explicit disposition:** if the Customer is deleted or no longer owned by the Coach after invitation creation but before acceptance, acceptance must fail without creating profile/mapping/relationship state. Decide whether the invitation is immediately Invalidated or remains Pending until expiry/revocation. If an Active relationship is discovered at acceptance, define whether the same-email Pending group is invalidated as part of the rejected outcome.

## 6. Proposed acceptance criteria for the slice

The slice is not design-complete until all criteria below are testably specified:

- **AC-01:** A Coach can initiate an invitation only from a Customer owned by that Coach and not soft-deleted.
- **AC-02:** Invitation creation does not require the Coach to identify, select, search for or create an AthleteProfile.
- **AC-03:** No pending invitation or error response reveals the existence of an unlinked AthleteProfile.
- **AC-04:** Acceptance requires an authenticated user with a verified email matching the invitation recipient under an explicitly specified normalization rule.
- **AC-05:** Acceptance reuses only the AthleteProfile already linked to the authenticated user; otherwise exactly one new profile is created and linked in the same transaction.
- **AC-06:** Profile link, winning Customer mapping, relationship activation, winning invitation transition, invalidation of every other Pending invitation with the same normalized recipient email, and audit/outbox intent are atomic or have an explicitly documented transactional boundary with no partial state.
- **AC-07:** Concurrent acceptances cannot create more than one active Coach relationship for an Athlete or more than one AthleteProfile for an Auth user.
- **AC-08:** A Coach cannot create or reactivate a mapping for another Coach's Customer, a deleted Customer or an unauthorized Athlete identity.
- **AC-09:** Mapping cardinality, archive/reactivation and historical relationship semantics are enforced by database constraints and authorized commands, not client checks.
- **AC-10:** Existing `coach_entities` schema, data and owner-only policies remain unchanged.
- **AC-11:** Negative authorization tests cover Coach A, Coach B, Athlete X, Athlete Y, dual-capability account and anonymous role.
- **AC-12:** All schema/RLS/RPC tests run on the pinned disposable environment with independent sessions for concurrency cases; test results are recorded as evidence.

## 7. Dependencies and stop conditions

| Dependency | Current status | Stop condition |
|---|---|---|
| Remote Supabase parity (CA-01) | Not verified | Do not finalize executable migration against unknown remote state |
| Disposable PostgreSQL/Supabase runtime (CA-02) | Not verified | Do not claim physical schema/RLS/concurrency validation |
| Invite-first identity-binding contract (CA-03/04) | Blocking mismatch found | Do not generate executable DDL/RPC implementation |
| Email canonicalization / Supabase Auth semantics | Product comparison rule approved; provider behavior evidence pending | Verify the pinned Supabase Auth behavior before implementation; no alias folding |
| D-05 privacy/legal | External gate | Do not define deletion/retention periods or account-deletion behavior without authoritative policy |
| D-09 email provider | External configuration gate | Email delivery provider integration remains out of this slice |

## 8. Out of scope

- Invitation delivery provider configuration and production email activation.
- Relationship block/revoke/archive implementation beyond the identity/mapping contract.
- Publication, execution, goals, measurements, statistics, calendar, export and deletion implementation.
- Media (CA-13/CA-40 deferred), billing, push notifications, offline writes and social/clinical features.
- Flutter implementation, routes, migrations, deployment, production data changes or remote Supabase mutation.

## 9. Cursor handover brief — analysis only

Cursor may be used to inspect repository source and propose alternatives for the identity-binding design. It must not write or modify application code, migrations, SQL/RLS/RPC files or remote Supabase state during this preparation task.

Cursor's analysis must:
1. Trace the current DDL, P2 constraints, P3 commands, P4 invite-first journeys and product rules.
2. Design and compare physical persistence options that all honor PD-UX-04/PD-UX-05: Pending invitation anchored to immutable Coach-owned Customer context; no mapping/profile FK required while Pending; mapping created only during verified acceptance.
3. For each model, explain schema changes, unique constraints, foreign keys, lock ordering, competing invitation behavior, idempotency, privacy implications and failure rollback.
4. Identify which requirements/decisions each model satisfies or conflicts with.
5. Recommend one model with explicit trade-offs, but leave adoption to the Project Owner.
6. Include proposed schema-level and independent-session concurrency test scenarios.
7. Make no changes and report every assumption.

## 10. Readiness decision

**BLOCKED — NOT READY FOR IMPLEMENTATION.**

The normalized-email competing-invitation rule (PD-UX-04) and acceptance-time mapping creation (PD-UX-05) are approved. CA-01/CA-02 evidence is absent; the pending-invitation physical schema, mapping archive/reactivation/cardinality, transaction/lock order and active-relationship conflict behavior remain to be finalized. The current SQL identity model still conflicts with the approved invite-first lifecycle and must be redesigned; the approved mapping timing is not reflected in the current draft. The next valid work is design reconciliation and evidence collection, not coding or migration authoring.

The overall preparation package remains **READY FOR IMPLEMENTATION PLANNING — SINGLE-OWNER MODEL**. This does not imply the first slice is implementation-ready, migration-ready or release-ready.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.

**CA-04 consequence:** Acceptance must revalidate that the invitation's Customer still exists and remains owned by the inviting Coach. If not, invalidate the invitation atomically and perform no identity, mapping or relationship writes.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.

**CA-04 consequence:** An already Active relationship for the resolved Athlete is a rejected acceptance outcome. Atomically invalidate the full same-normalized-email Pending group; preserve the existing relationship and create no mapping/profile/relationship side effects.



## 11. CA-03/CA-04 logical design closure (2026-12-18)

The authoritative logical implementation contract is now **docs/coach-athlete-ca03-ca04-implementation-contract.md**. It supersedes the open design questions and provisional recommendations in §§5–10 wherever they conflict. In particular, it closes the Customer-context persistence behavior, mapping archive/reactivation/cardinality, PD-UX-06/07 acceptance outcomes, transaction ordering, idempotency, privacy and verification design.

**Updated readiness:** logical design complete; CA-01 remote Supabase inventory and CA-02 disposable pinned PostgreSQL/Supabase runtime remain evidence gates. Do not mark the slice migration-ready or release-ready until those gates and the contract's runtime proof obligations pass. No code, executable migration or remote mutation is authorized by this document update.

The implementation contract specifies a transaction-scoped lock protocol and typed committed rejection outcomes. Exact DDL, FK representation for Customer deletion, lock primitive/hash implementation, grants/RLS and RPC signatures must be validated against the repository and pinned environment before implementation.


## 12. CA-01/CA-02 repository evidence assessment (2026-12-18)

The repository-side preliminary inventory is recorded in **docs/coach-athlete-ca01-ca02-environment-readiness.md**. It enumerates seven tracked Supabase migrations, one commented/manual `coach_entities_rls.sql` checklist, eight Edge Function directories, the configured project reference and the current absence of a pinned Supabase CLI/PostgreSQL runtime or automated DB test workflow.

**CA-01 remains Open:** no connected Supabase project was available for remote migration-history, schema, grants, RLS, functions, Storage or drift inspection. The repository list is not proof of remote parity.

**CA-02 remains Open:** no pinned disposable runtime, reset procedure or clean migration replay has been evidenced. The existing Customer table uses composite key `(user_id,type,id)`, a soft-delete flag, and owner-authorized hard DELETE; therefore the PD-UX-06 invitation reference must survive hard deletion and must not cascade-delete Pending invitations.

The same assessment records a README architecture wording discrepancy: README says Supabase is Auth-only, while migrations and AGENTS describe remote Coach entities, billing and backup Storage. Do not silently choose an architecture narrative; resolve against the approved architecture baseline.

Next step requires connecting Supabase and confirming project/environment. First remote operation must be read-only inventory. No remote mutation or migration is authorized.


## 12. CA-01 remote Supabase inventory update — 2026-12-18

This section supersedes prior CA-01 statements in §§5–10 that remote Supabase access was unavailable or that the remote inventory remained wholly uninspected.

The Project Owner confirmed Supabase project ref `owtkzvphhapjdfibmebl`. A read-only remote inventory is documented in **docs/coach-athlete-ca01-ca02-environment-readiness.md**.

CA-01 inventory has been performed, but parity remains OPEN:
- Remote migration history has six entries versus seven tracked migrations. The `access_waitlist` table exists without a corresponding remote migration-history record; the `coach_entities_customer_maximal` migration has a timestamp mismatch.
- Both JSONB `coach_entities` and normalized Coach persistence tables contain data. Current source-of-truth and cross-model identity mapping are not proven.
- Three Critical RLS findings affect `public.custom_exercises`, `public.audit_events` and `public.idempotency_records`. The first contains 60 rows. No records were read and no remediation was applied.
- The remote schema contains no Coach–Athlete invitation, profile, mapping or relationship tables/functions. This remains expected for the documentation-only slice.

CA-02 remains OPEN: no pinned disposable local Supabase/PostgreSQL runtime, reset procedure, clean replay or executable RLS/concurrency proof has been produced.

The security findings must be handled through a separate explicit remediation scope. This inventory did not execute DDL/DML, apply migrations, create database branches, change project/Auth/Storage settings, deploy functions or alter production data. The existing CA-03/CA-04 logical contract remains unchanged; its physical schema and data-source assumptions must be reconciled with the newly observed remote persistence surfaces before executable migration design.

## 13. Current first-slice readiness — 2026-12-18

This section supersedes earlier status statements in §§1–12 where they describe unresolved CA-03/CA-04 product design or claim that the remote inventory has not been performed.

- **Product decisions:** PD-UX-01–PD-UX-07 approved; use `docs/coach-athlete-ca03-ca04-implementation-contract.md` as the normative lifecycle contract.
- **CA-01 waitlist ledger:** missing `20261012120000` row accepted as a historical exception by the Project Owner. No `migration repair`, SQL replay or production mutation.
- **CA-01 persistence path:** current inspected Flutter repositories use `coach_entities` as cloud SoT with Drift as cache. Normalized tables coexist remotely, but their provenance/external consumers are unknown. Preserve them; do not mutate their data or grants/RLS as part of this slice.
- **CA-02:** runtime/test design complete; runtime replay, RLS and concurrency tests remain Not run / Blocked and are mandatory before migration acceptance/deployment.
- **CA-03/CA-04:** logical design complete. The physical DDL/RPC/grants package remains a non-executable design task; the existing SQL draft is incompatible and must not be used as migration baseline.

**Readiness:** Ready for implementation planning and detailed physical-design work. Not yet Ready for database implementation, migration or release. No implementation or remote mutation is authorized by this status.


Physical-design handover: `docs/coach-athlete-ca03-ca04-physical-design-proposal.md`. It is a non-executable proposal for owner review; the old SQL draft remains blocked and must not be used as a migration baseline.

## 14. CA-02 execution route update — 2026-12-18

A viable runtime host is now identified: the repository's existing GitHub Actions platform can run a local-only Supabase stack on an ephemeral `ubuntu-latest` runner. This requires neither local Docker on the Project Owner's machine nor a hosted Supabase project. The dedicated database workflow and executable test harness are not yet created or run.

CA-02 remains **Not run** until that workflow is implemented and its migration replay, catalog, RLS and independent-session concurrency suites produce retained evidence. See `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md` §15.

## 15. RTI implementation package and current disposition — 2026-12-18

This section supersedes the earlier BLOCKED/NOT READY wording in §§1, 7, 10 and 13 where the remaining logical and physical design work is now consolidated.

The authoritative implementation handover is **`docs/coach-athlete-ca03-ca04-rti-implementation-package.md`**. It contains:
- bounded scope and exclusions;
- physical persistence target for AthleteProfile, mapping, invitation, relationship, Athlete block history, audit, idempotency and encrypted outbox;
- Auth deletion disposition, verified-email contract, Customer row-lock/delete-race protocol and shared Athlete/Coach block-pair coordination;
- exact advisory-lock derivation and global lock order;
- RPC input/behavior/result contracts;
- RLS, grants and function-owner security boundary;
- migration sequence, implementation task breakdown, acceptance criteria and Cursor handover prompt.

The physical proposal companion is **`docs/coach-athlete-ca03-ca04-physical-design-proposal.md` §11**. It closes PHY-01–PHY-09 as design dispositions while preserving runtime proof as a mandatory gate.

### Readiness reconciliation

| Dimension | Current status |
|---|---|
| Product decisions PD-UX-01–08 | Complete | Block/identity conflict resolved using acceptance-time enforcement when identity is unknown |
| CA-01 bounded inventory and waitlist disposition | Complete for this slice; accepted historical exception, no repair/replay |
| CA-01 normalized-table provenance | Separate open investigation; no dependency while non-interference boundary is preserved |
| CA-03/CA-04 logical contract | Complete |
| CA-03/CA-04 physical implementation target | Prepared for Project Owner review |
| Task-level implementation backlog | Defined in RTI package §11 |
| CA-02 runtime/Auth/Vault/RLS/concurrency evidence | Not run; mandatory before accepting/deploying DB changes |
| Project Owner self-review/acceptance | Pending |
| Migration/release readiness | Not ready; separate gates remain |

**Current disposition:** READY FOR IMPLEMENTATION PACKAGE REVIEW; not yet marked READY FOR IMPLEMENTATION until the Project Owner accepts the physical decisions and completes the self-review in the RTI package §13. No application implementation, migration, test/CI workflow or remote Supabase mutation is authorized by this document update.


## 16. Project Owner approval — physical design and RTI plan — 2026-12-18

The Project Owner approved the physical design target in docs/coach-athlete-ca03-ca04-rti-implementation-package.md §§3–10 and its RTI-01–RTI-10 task plan.

The design and task plan are accepted for the bounded slice. Full PR-diff self-review and task-level estimates based on actual repository touchpoints remain outstanding; until recorded, the slice is not labelled READY FOR IMPLEMENTATION. CA-02 runtime and applicable Auth/security evidence remain mandatory before database-change acceptance. No implementation, migration, test/CI workflow or remote Supabase mutation is authorized by this approval.


## 17. Owner review complete, estimates recorded and bounded RTI status — 2026-12-18

The Project Owner confirmed that the complete PR #347 diff review is complete and acceptable. Together with the previously recorded approval of physical design §§3–10 and RTI-01–RTI-10, the owner review conditions are satisfied. Initial estimates and their repository evidence are recorded in RTI package §11.1.

**Bounded CA-03/CA-04 identity and mapping foundation: READY FOR IMPLEMENTATION.** The estimated base effort is 23–37.5 person-days; the planning envelope including 15–20% contingency is approximately 27–45 person-days. RTI-01 is the first task and must validate Customer CRUD/delete consumers, including the observed Flutter soft-delete path and whether any external hard-delete path exists.

CA-02 runtime/Auth/Vault/RLS/concurrency evidence remains mandatory before database-change acceptance or deployment. Migration and release readiness remain blocked by their separate evidence gates. This status does not authorize or represent that implementation, migrations, tests or CI workflows have started.
