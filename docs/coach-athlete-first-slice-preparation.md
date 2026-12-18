# Coach–Athlete — First Slice Preparation: Identity and Customer Mapping

**Status:** BLOCKED — design reconciliation and environment evidence required  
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
- At most one active Coach relationship per Athlete; first successful acceptance invalidates competing pending invitations under the adopted product rule.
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
2. **Mapping creation timing:** Is the Customer mapping created as an unbound row when the invitation is sent, or created only during successful acceptance?
3. **Acceptance transaction:** How are profile reuse/create, mapping binding/creation, relationship activation, invitation consumption, audit and outbox intent committed atomically?
4. **Competing invitations:** How are other Pending invitations for the same eventual AthleteProfile identified when the profile identity is resolved only at acceptance? Is verified recipient email sufficient, and what are the consequences of email changes or multiple pending addresses?
5. **Uniqueness:** How are one active mapping per Coach/Athlete, one pending invitation per Coach/Customer, one active Coach per Athlete and mapping archive/reactivation enforced under the chosen lifecycle?
6. **Lock order:** Which stable coordination key is locked before profile/invitation/mapping/relationship rows, and how are concurrent invitation creation and acceptance serialized?
7. **Privacy:** Do all list, conflict and error responses avoid disclosing whether an unrelated or unlinked AthleteProfile exists?

A candidate direction to evaluate is to persist the Pending invitation against the Coach-owned Customer context without requiring an AthleteProfile ID, then bind the profile and mapping during verified acceptance. This is a design option only; it is not an adopted decision. It must solve competing-invitation invalidation and concurrency without introducing email-based identity linking.

## 6. Proposed acceptance criteria for the slice

The slice is not design-complete until all criteria below are testably specified:

- **AC-01:** A Coach can initiate an invitation only from a Customer owned by that Coach and not soft-deleted.
- **AC-02:** Invitation creation does not require the Coach to identify, select, search for or create an AthleteProfile.
- **AC-03:** No pending invitation or error response reveals the existence of an unlinked AthleteProfile.
- **AC-04:** Acceptance requires an authenticated user with a verified email matching the invitation recipient under an explicitly specified normalization rule.
- **AC-05:** Acceptance reuses only the AthleteProfile already linked to the authenticated user; otherwise exactly one new profile is created and linked in the same transaction.
- **AC-06:** Profile link, Customer mapping, relationship activation, winning invitation transition, competing invitation invalidation and audit/outbox intent are atomic or have an explicitly documented transactional boundary with no partial state.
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
| Email canonicalization / Supabase Auth semantics | Evidence pending | Do not invent normalization beyond the adopted conservative rule |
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
2. Present at least two viable pending-invitation/mapping lifecycle models.
3. For each model, explain schema changes, unique constraints, foreign keys, lock ordering, competing invitation behavior, idempotency, privacy implications and failure rollback.
4. Identify which requirements/decisions each model satisfies or conflicts with.
5. Recommend one model with explicit trade-offs, but leave adoption to the Project Owner.
6. Include proposed schema-level and independent-session concurrency test scenarios.
7. Make no changes and report every assumption.

## 10. Readiness decision

**BLOCKED — NOT READY FOR IMPLEMENTATION.**

The candidate slice is sufficiently bounded for focused design work, but CA-01/CA-02 evidence is absent and the current SQL identity model conflicts with the adopted invite-first product decision. The next valid work is design reconciliation and evidence collection, not coding or migration authoring.

The overall preparation package remains **READY FOR IMPLEMENTATION PLANNING — SINGLE-OWNER MODEL**. This does not imply the first slice is implementation-ready, migration-ready or release-ready.
