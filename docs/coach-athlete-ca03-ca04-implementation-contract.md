# Coach–Athlete — CA-03/CA-04 Identity, Invitation and Mapping Implementation Contract

**Status:** Logical implementation contract complete; environment proof pending  
**Date:** 2026-12-18  
**Applies to:** CA-03, CA-04, CA-06 and CA-07  
**Supersedes:** Open identity/mapping design questions in coach-athlete-first-slice-preparation.md and conflicting invite-first locking prose in earlier P2/P3/RPC drafts  
**Normative decisions:** PD-UX-01–PD-UX-08; BASE-001–BASE-110  
**Mode:** Specification only. No code, executable migration, remote Supabase change or deployment is authorized.

## 1. Purpose and readiness boundary

This document closes the logical design contract for the first identity/mapping slice. It defines aggregate boundaries, state transitions, acceptance transaction, mapping lifecycle, concurrency protocol, idempotency outcomes, privacy behavior and verification cases.

It does not claim that the current SQL draft is valid or that the design has been verified against live Supabase. CA-01 remote inventory and CA-02 disposable pinned runtime remain mandatory evidence gates. Final DDL, exact RPC signatures, grants/RLS and PostgreSQL-specific behavior must be produced and tested against those environments.

**Readiness:** CA-03/CA-04 are specified at logical-contract level and ready for implementation planning. They are not yet migration-ready or release-ready. The slice must not be marked implementation-ready until CA-01/CA-02 and the runtime proof obligations in §11 are satisfied.

## 2. Normative product constraints

1. Coach starts from a Customer owned by that Coach. Coach never searches, selects, claims, creates or merges an AthleteProfile.
2. A Pending invitation exists independently of AthleteProfile and Customer–Athlete mapping. It stores neither athlete_profile_id nor mapping_id.
3. AthleteProfile reuse is permitted only when already linked to the accepting authenticated Supabase Auth user. Email, name and phone are never profile identity lookup keys.
4. If no profile is linked to the accepting Auth user, exactly one profile is created and linked as part of successful acceptance.
5. Customer–Athlete mapping is created or reactivated only during successful verified acceptance. No provisional/unbound mapping exists while Pending.
6. Invitation recipient email and normalized comparison value are immutable after issue. Normalization is case-insensitive lower(trim(email)); plus-tags, dots and provider-specific aliases are not folded.
7. Successful acceptance invalidates every other Pending invitation with the same normalized recipient email in the same transaction.
8. The accepting Auth user's email must currently be verified and normalize to the stored invitation recipient.
9. If the referenced Customer is deleted, soft-deleted, wrong-type or no longer owned by the inviting Coach at acceptance, the attempted invitation and its same-email Pending group are invalidated atomically. No profile, mapping or relationship is created or linked.
10. If the resolved Athlete identity already has an Active Coach–Athlete relationship, acceptance is rejected, the existing relationship is preserved, and every Pending invitation in the same normalized-email group is invalidated atomically. No new profile, mapping or relationship side effect is allowed.
11. At most one Active Coach–Athlete relationship exists per AthleteProfile across all Coaches.
12. At most one non-archived Customer mapping exists per Coach/AthleteProfile, including across distinct Customer rows.
13. Email is a temporary invitation-correlation key only. After acceptance, Auth user ID and its linked AthleteProfile are the identity anchor. Later Auth email changes do not alter the mapping.
14. Different normalized recipient addresses are not presumed to identify the same person. An already Active relationship remains a hard conflict when a second-address invitation is presented.
15. Existing public.coach_entities remains Coach-owned and is not converted into Athlete identity. No billing or publication-media scope is introduced.

## 3. Aggregate and persistence contract

### 3.1 AthleteProfile

- Stable profile primary key.
- Auth user link is nullable only where the wider baseline permits a legacy/unlinked profile.
- Unique non-null Auth user link: one Auth user can link to at most one AthleteProfile.
- Auth linkage is server-controlled; client profile updates cannot set or change it.
- No unique constraint or lookup on email, display name or phone may resolve an unlinked profile.
- Acceptance resolves only by authenticated auth.uid(). If one linked profile exists, reuse it. If none exists, create and link exactly one in the same transaction as successful acceptance.
- A uniqueness conflict is a concurrency signal: re-read the canonical linked profile under the same coordination protocol. Never create a second profile.
- Inconsistent identity state fails closed; do not repair by email matching.

### 3.2 Customer–Athlete mapping

The mapping represents an established explicit Coach-owned Customer ↔ AthleteProfile association. It is not an invitation placeholder.

Logical fields:
- Stable mapping ID.
- Immutable coach_user_id, customer_id and athlete_profile_id after first establishment.
- Server-generated created_at, archived_at and archive/reactivation audit metadata.
- Customer ownership, entity type and deletion state are checked against the authoritative Coach entity inside the command transaction.
- Athlete never receives Customer ID or mapping row.

Lifecycle:
- Resolve the exact (Coach, Customer, AthleteProfile) tuple.
- Existing non-archived exact mapping: reuse.
- Existing archived exact mapping: reactivate the same row; do not create a new generation.
- Existing mapping for the same Coach/Customer but a different AthleteProfile: fail closed; never silently reassign a Customer.
- Existing non-archived mapping for the same Coach/AthleteProfile but a different Customer: fail closed; do not create a second active mapping.
- Insert only if no conflicting invariant exists.
- Mapping archive is distinct from relationship revocation. Relationship revocation alone does not silently rewrite mapping history.
- Re-acceptance after revocation may reuse/reactivate the same mapping only for the exact Coach/Customer/Athlete tuple and only when no conflicting Active relationship exists.
- Archive/reactivation is an authorized server command with audit actor/time; client DML is prohibited.

Required logical uniqueness:
- Unique Coach/Customer association across mapping history, preventing silent Customer rebinding.
- Partial unique non-archived mapping on (coach_user_id, athlete_profile_id).
- Retain composite keys only when consumed by actual relationship FKs.
- Exact SQL index/FK names and legacy duplicate remediation are deferred to physical review after CA-01/CA-02.

### 3.3 Pending invitation

Logical fields:
- Invitation ID.
- Immutable coach_user_id and customer_id.
- Immutable raw recipient delivery address and normalized comparison value.
- Token hash only; never raw token at rest.
- Optional message under existing length/content rules.
- Server-generated creation/expiry and terminal-state metadata.
- Status: Pending, Accepted, Rejected, Revoked, Expired or Invalidated.
- No athlete_profile_id and no mapping_id in the invitation persistence contract.

The Customer context must remain verifiable at acceptance even if the Customer becomes unavailable. Pending invitations must not be cascade-deleted when the Customer is deleted. If Customer storage uses soft deletion, preserve the row and tombstone fields. If hard deletion is supported, preserve the immutable Customer identifier on the invitation without a cascading FK and explicitly verify existence/ownership. Exact FK representation is a CA-01 physical-inventory decision; behavior is invariant.

Invitation ownership is determined by immutable Coach ID + Customer ID, then revalidated against current Customer owner/state at acceptance. Ownership transfer does not transfer a Pending invitation to the new owner.

### 3.4 Relationship

- Relationship is a generation separate from invitation and mapping.
- Immutable parties: Coach Auth user, AthleteProfile, mapping ID and accepted invitation provenance.
- Status: Active or Revoked. Revoked is terminal; a later relationship requires a new invitation and a new relationship ID.
- Partial unique constraint enforces at most one Active relationship per AthleteProfile.
- Relationship FK proves mapping belongs to the same Coach and AthleteProfile.
- Rejected acceptance never modifies the existing Active relationship.

## 4. State transitions and command outcomes

### 4.1 Invitation transitions

| Current state | Command/event | Next state | Required behavior |
|---|---|---|---|
| Pending | Verified acceptance succeeds | Accepted | Create/reuse profile, mapping and Active relationship; invalidate same-email competitors atomically |
| Pending | Customer unavailable/not Coach-owned | Invalidated | Invalidate same-email Pending group; no identity/mapping/relationship writes |
| Pending | Resolved Athlete already has Active relationship | Invalidated | Reject; invalidate same-email Pending group; preserve existing relationship |
| Pending | Recipient rejects | Rejected | No profile/mapping/relationship write |
| Pending | Inviting Coach revokes | Revoked | Token immediately unusable |
| Pending | Server expiry materialized | Expired | Persist terminal state before returning expiry result |
| Any terminal state | Accept/reject/revoke replay | Unchanged | Safe terminal result; never reopen |

Expiry timestamp is authoritative even if cleanup has not materialized Expired. Acceptance of an expired Pending invitation persists Expired and returns a typed result in a transaction that commits the transition; do not raise an exception that rolls it back.

### 4.2 Acceptance outcome matrix

| Condition, checked in authoritative order | Outcome | Profile write | Mapping write | Relationship write | Invitation group |
|---|---|---:|---:|---:|---|
| Auth absent, unverified or email mismatch | Safe rejection | No | No | No | Unchanged |
| Token invalid, invitation absent or not Pending | Safe unavailable result | No | No | No | Unchanged |
| Invitation expired | Expired result | No | No | No | Attempted invitation becomes Expired |
| Customer absent/deleted/wrong-type/not Coach-owned | customer_unavailable | No | No | No | Same-email Pending group Invalidated |
| Linked Athlete has Active relationship | active_relationship_exists | No new link/profile | No | No | Same-email Pending group Invalidated |
| No Active relationship; exact mapping reusable | Success | Reuse linked profile | Reuse/reactivate mapping | Create one Active relationship | Winner Accepted; others Invalidated |
| No linked profile; no Active relationship possible | Success | Create/link exactly one | Create mapping | Create one Active relationship | Winner Accepted; others Invalidated |
| Mapping/customer identity conflict | mapping_conflict | Rollback | Rollback | Rollback | No partial transition |

**Ordering:** Customer validity is checked before profile resolution (PD-UX-06). Active relationship is checked only after authoritative Auth-linked AthleteProfile resolution (PD-UX-07). Email matching alone never resolves a profile.

## 5. Transaction and concurrency protocol

### 5.1 Coordination keys

Use transaction-scoped PostgreSQL advisory locks as the logical serialization mechanism, subject to confirmation on the pinned runtime:
- invitation-email key: namespace + normalized recipient email;
- Auth-user key: namespace + authenticated Auth user UUID;
- Customer row lock: authoritative Customer row; an additional advisory Customer key is unnecessary unless runtime evidence shows row locking is insufficient.

Compute lock keys server-side in the database from canonical namespace and input. Hash collisions may over-serialize but must not weaken correctness. Do not use process-local mutexes or client-side locks. Exact hash function/seed are implementation details to pin and test.

### 5.2 Global lock order

Every command touching this lifecycle follows this order:
1. Normalized-recipient-email transaction advisory lock, when applicable.
2. Auth-user transaction advisory lock, when applicable.
3. Relevant Customer row(s), ascending stable Customer ID order; re-read owner/type/deletion state.
4. Invitation rows, ascending immutable invitation ID order.
5. AthleteProfile row for Auth user; create/link only after Customer validation.
6. Mapping rows in stable (coach_user_id, customer_id, athlete_profile_id) order.
7. AthleteProfile row, then mapping row(s) in stable tuple order.
8. Athlete/Coach block row(s), stable primary-key order.
9. Active relationship rows/check and relationship insert.
10. Invitation transitions, audit and outbox intents in the same transaction.

No command may acquire a later resource class and then request an earlier class. For multiple rows of one class, sort by stable primary key. Re-read state after locks. Any exception requires documented deadlock/concurrency proof before coding.

### 5.3 Invitation creation

1. Authenticate Coach; derive Coach ID from Auth context.
2. Validate input and normalize recipient.
3. Acquire recipient-email coordination lock.
4. Lock and revalidate Customer; require exists, correct entity type, not deleted and owned by authenticated Coach.
5. Lock any Pending invitation for the same Coach/Customer context in stable ID order.
6. Enforce one Pending invitation per Coach/Customer. Same-recipient retry returns the safe canonical existing state. A different-recipient replacement requires explicit revoke followed by create; never silently overwrite recipient/token. Materialize stale expiry before replacement.
7. If an exact existing Coach/Customer mapping exists, lock its AthleteProfile then mapping and check the block/Active-relationship state before creating an invitation. If blocked or already Active, return a generic unavailable outcome. If no mapping exists, do not resolve a profile by recipient email; continue without profile/block lookup. Persist immutable invitation Customer context and recipient values; do not create a profile or mapping.
8. Persist audit and delivery outbox intent atomically. Email is asynchronous after commit.
9. Return invitation ID and raw token only to controlled delivery path; never expose token hash.

### 5.4 Verified acceptance

1. Derive Auth user ID and current email/verification from server Auth context; ignore client actor/email claims.
2. Read immutable invitation recipient only as an untrusted locator; acquire its normalized-email lock.
3. Acquire Auth-user coordination lock.
4. Lock the winning invitation's Customer row; lock the winning invitation and all same-normalized-email Pending invitations in ascending invitation ID order. Re-read token hash, Pending state, expiry, recipient and immutable context.
5. Verify current Auth email is verified and normalizes to invitation recipient. Mismatch fails without profile lookup or group disclosure.
6. Verify Customer exists, is correct type, not deleted and still owned by inviting Coach. If not, invalidate the same-email Pending group, persist minimal audit intent, commit, return typed customer_unavailable. Do not resolve/create/link a profile.
7. Resolve AthleteProfile only by authenticated Auth user ID. Never query unlinked profiles by email/name/phone. If no linked profile exists, create/link exactly one after Customer validation; a newly created profile cannot have a prior Athlete/Coach block.
8. Check an active block for the resolved AthleteProfile and inviting Coach before mapping or relationship writes. If blocked, invalidate every same-email Pending invitation with reason `coach_blocked`, persist minimal audit/idempotency receipt, commit and return generic `invitation_unavailable`. No mapping or relationship is created.
9. If linked profile has an Active relationship, invalidate all same-email Pending invitations, preserve relationship and mapping, persist audit intent, commit, return active_relationship_exists. Do not create a mapping or relationship.
10. Resolve exact Coach/Customer/Profile mapping. Reuse active exact mapping; reactivate archived exact mapping; create if absent. Fail closed on conflicting Customer or Coach/Athlete mapping.
11. Insert one Active relationship. Partial unique Active relationship constraint is final concurrency guard.
12. Mark winner Accepted and all other same-email Pending invitations Invalidated. Persist audit and outbox intent for successful relationship event.
13. Commit once. Unexpected DB error rolls back profile, mapping, relationship, invitation, audit and outbox writes.
14. Return only minimal authorized relationship summary.

### 5.5 Concurrency guarantees

- Same-email invite creation and acceptance serialize on the same normalized-email key.
- Different-email acceptances for the same Auth user serialize on Auth-user key.
- Two acceptances cannot create duplicate profile links; unique Auth-user invariant is final guard.
- Two invitations for the same Coach/Customer serialize on Customer row and invitation state.
- Mapping create/reactivation is protected by unique constraints and stable mapping locks.
- Relationship insertion is protected by unique Active relationship constraint.
- Block creation and invitation/acceptance checks serialize on the same AthleteProfile/block rows; a block cannot be bypassed by a concurrent acceptance.
- Known constraint conflicts map to stable typed domain outcomes; unknown violations remain server errors and roll back.
- Concurrency tests use independent DB sessions and real pinned PostgreSQL/Supabase behavior, not mocks or a single transaction.

## 6. Idempotency and error contract

Idempotency key scope: (authenticated_actor_id, operation_name, idempotency_key), with canonical request hash. Same key + same hash returns same logical outcome; same key + different hash returns idempotency_conflict.

- Successful acceptance replay returns current authorized relationship projection, not stale sensitive response payload.
- Replay after relationship revocation reauthorizes and cannot disclose protected Athlete data.
- PD-UX-06/07 rejected outcomes that invalidate invitations commit terminal state and a minimal idempotency receipt.
- Expiry materialization also commits with typed result.
- Failure before commit leaves no transition or success receipt.
- Raw tokens are never stored in idempotency payloads.
- Receipt retention duration remains an operational/privacy input; do not invent one.

Stable outcomes: invitation_unavailable, verified_email_required, recipient_email_mismatch, invitation_expired, customer_unavailable, active_relationship_exists, mapping_conflict, idempotency_conflict, rate_limited, dependency_unavailable. Client-visible errors never expose Customer IDs, other Coach invitations, token hashes, Auth emails or profile existence.

## 7. Authorization, RLS and privacy

- Authenticated clients have no direct INSERT/UPDATE/DELETE on identity links, mapping, invitation/relationship lifecycle, idempotency, audit or outbox.
- Mutations use narrow server-side RPCs with fixed search_path, least-privilege owner and explicit authorization.
- RLS is defense in depth, not a replacement for transaction authorization.
- Coach reads/manages only own Customer mappings and invitations.
- Athlete cannot read Customer IDs or mapping rows.
- Athlete inbox is a narrow server-side projection filtered by current verified Auth email; no broad invitation table SELECT by email.
- Token hash/raw token never appear in ordinary reads, logs, analytics or error payloads.
- No profile lookup/disclosure by email, name or phone.
- Every resource read rechecks relationship authorization; notification existence and idempotency replay do not grant access.
- Customer ownership is checked at creation and acceptance. Ownership transfer does not transfer Pending invitation.
- CoachProfile disclosure remains empty until field allowlist and visibility are explicitly approved.

## 8. Required physical schema changes from current draft

The current docs/sql/coach-athlete-schema-review.sql is incompatible and remains a non-executable review artifact.

Required redesign:
1. Remove Pending invitation's NOT NULL AthleteProfile and mapping dependencies.
2. Persist immutable coach_user_id + customer_id on invitation; preserve target identifier through Customer unavailability.
3. Remove invitation-to-mapping composite FK that requires mapping before acceptance.
4. Keep relationship-to-mapping integrity after acceptance, with composite FK proving matching Coach/Athlete.
5. Confirm unique linked Auth-user identity.
6. Add unique Coach/Customer mapping history identity and partial unique non-archived Coach/Athlete mapping.
7. Add partial unique Active relationship per AthleteProfile.
8. Define invitation state/timestamp truth table, including Invalidated actor/reason/time and group invalidation.
9. Make recipient raw/normalized fields immutable after issue; normalization is generated or set only by trusted server logic.
10. Prevent hard Customer deletion from cascade-deleting Pending invitations before invalidation can be recorded.
11. Remove indexes/constraints assuming one invitation maps to one AthleteProfile before acceptance.
12. Retain composite uniqueness only when consumed by a real FK.

No executable SQL is included. Generate final DDL only after CA-01/CA-02.

## 9. Verification catalogue additions

All cases are Designed — not run until implementation environment exists.

| Test ID | Scenario | Required assertions |
|---|---|---|
| ID-016 | Pending invite for first-time recipient | Customer context stored; no profile or mapping created |
| ID-017 | Customer deleted/soft-deleted after invite | Same-email group invalidated; no profile/mapping/relationship write |
| ID-018 | Customer ownership transferred after invite | Same as ID-017; new owner does not inherit invite |
| ID-019 | Exact archived mapping exists | Same mapping row reactivated; no duplicate |
| ID-020 | Customer mapping points to another Athlete | Fail closed; no reassignment or partial writes |
| ID-021 | Active Coach/Athlete mapping points to another Customer | Fail closed; uniqueness preserved |
| ID-022 | Existing Active relationship for linked Athlete | Reject; invalidate same-email group; preserve relationship/mapping/profile |
| ID-023 | Same-email concurrent acceptance by different Coaches | One winner at most; no partial profile/mapping/relationship |
| ID-024 | Different-email concurrent acceptance by same Auth user | Auth lock serializes; one Active relationship at most |
| ID-025 | Concurrent invite creation for same Coach/Customer | At most one Pending; no recipient mutation |
| ID-026 | Auth email changes before acceptance | Old invite mismatch; no profile lookup; revoke/resend required |
| ID-027 | Auth email changes after acceptance | Existing Auth/Profile mapping remains stable |
| ID-028 | Same idempotency key/payload retried | Same logical result; no duplicate domain/outbox records |
| ID-029 | Same idempotency key with changed payload | idempotency_conflict; no side effect |
| ID-030 | Expired invite accepted before cleanup | Expired transition commits; no profile/mapping/relationship |
| ID-031 | Customer hard-delete race vs acceptance | No cascade loss; acceptance or unavailable outcome is atomic |
| ID-032 | Mapping archive/reactivation race | One canonical mapping row; no duplicate active mapping |
| ID-033 | Direct client DML against protected tables | Denied by grants/RLS |
| ID-034 | Error/list/inbox enumeration attempts | No unrelated/unlinked profile, Customer or invitation existence disclosed |
| ID-035 | Exact mapping identifies a blocked Athlete at invitation creation | Generic unavailable result; no invitation/outbox delivery; no block/profile disclosure |
| ID-036 | Unmapped recipient is blocked Coach/Athlete at acceptance | Pending invite may exist; acceptance resolves Auth-linked profile, invalidates same-email group with `coach_blocked`; no mapping/relationship write |
| ID-037 | Block races with mapped invitation creation or verified acceptance | Shared pair advisory lock serializes outcomes; if block commits first, invitation/acceptance is denied; if relationship acceptance commits first, later block does not revoke it |
| ID-038 | Direct block-table access or another Coach probes block state | Direct DML/read denied; no block existence, Athlete identity or block history disclosed to unrelated Coach |
| ID-039 | Athlete blocks Coach from a verified Pending invitation | If an AthleteProfile already exists for `auth.uid()`, block derives Coach from invitation and invalidates same-Coach/same-email Pending invitations; if no profile exists, no profile/block row is created and rejection remains available |

Existing INV-022 and INV-023 remain authoritative for PD-UX-06/07. ID-035–ID-039 cover PD-UX-08 block/privacy/concurrency enforcement and must be linked to BASE-110 in traceability. All cases remain Designed — not run.

## 10. CA-03/CA-04 acceptance criteria

CA-03 complete when:
- [ ] AthleteProfile identity is Auth-user anchored; linked Auth user is unique.
- [ ] No email/name/phone identity matching exists.
- [ ] Auth-link create/reuse is serialized and server-only.
- [ ] Unlinked historical profiles remain undiscoverable and unclaimable.
- [ ] Auth deletion/recreation remains gated by D-05/Platform policy; no automatic recovery.

CA-04 complete when:
- [ ] Pending invitation references only immutable Coach + Customer context and recipient; no Profile/Mapping FK.
- [ ] PD-UX-04 normalization/competing-invitation rules are implemented.
- [ ] PD-UX-05 mapping creation timing is implemented.
- [ ] PD-UX-06 Customer failure invalidates same-email Pending group without identity side effects.
- [ ] PD-UX-07 Active relationship rejects acceptance and invalidates same-email group without new profile/mapping/relationship.
- [ ] PD-UX-08 mapped blocked targets are denied at invitation creation; unmapped targets are checked after Auth-linked profile resolution at acceptance; no email-based profile lookup is used.
- [ ] Mapping archive/reactivation/cardinality rules are represented in physical design.
- [ ] Lock order, idempotency and typed committed rejection outcomes are specified and tested.
- [ ] Privacy-safe inbox, errors, RLS and grants are specified and tested.
- [ ] Clean migration replay and independent-session concurrency tests pass on pinned runtime.
- [ ] Remote Supabase parity/drift is reconciled before migration deployment.

## 11. External evidence gates — not waived

| Gate | Evidence still required | Effect if absent |
|---|---|---|
| CA-01 Remote Supabase inventory | Authorized schema, migration history, grants, RLS, functions, Storage and drift report | Do not finalize migration sequence or deploy |
| CA-02 Disposable runtime | Pinned PostgreSQL/Supabase versions, clean replay, reset procedure and health evidence | Do not claim DDL/RPC/concurrency verified |
| Supabase Auth canonicalization | Runtime proof current verified email comparison is compatible with lower(trim(email)) | Do not enable acceptance |
| D-05 Privacy/legal | Retention, deletion, legal hold and backup propagation policy | Deletion-sensitive behavior remains blocked |
| D-09 Email | Provider/account/domain/sender/secrets/rate limits and delivery test | Do not activate production invitation delivery |
| D-07 Operations | Numeric SLO, RPO/RTO and restore evidence | No production readiness claim |
| D-10 Capacity | Workload/capacity evidence | No production rollout claim |

## 12. Implementation sequence after evidence gates

1. Complete CA-01/CA-02; record runtime and remote inventory references.
2. Reconcile this contract with repository schema and existing Customer deletion behavior.
3. Produce dependency-complete physical schema and migration plan; remove obsolete invitation/Profile/Mapping FK chain.
4. Implement identity/mapping/invitation RPCs with global lock order and idempotency.
5. Implement RLS/grants and least-privilege function ownership.
6. Run unit/contract tests, then independent-session integration/concurrency tests.
7. Capture test evidence with commit SHA, runtime version, test ID, timestamp and sanitized artifacts.
8. Update traceability, status, roadmap and Cursor handover with actual results.
9. Only then mark bounded slice READY FOR IMPLEMENTATION. Release readiness remains separate.

## 13. Cursor handover

Treat this document and approved BASE/PD-UX decisions as normative. Before changing files, Cursor must inspect repository migrations and existing Customer ownership/deletion implementation; compare local schema with CA-01 remote inventory; validate all FK/unique/index dependencies affected by removing invitation Profile/Mapping references; propose exact DDL/RPC/RLS/grant changes and test plan for owner review; and report conflicts rather than silently changing product behavior.

Do not run remote mutations, deploy migrations, alter production data or widen scope without explicit Project Owner authorization. The Project Owner is the sole Product Owner, Engineering Owner and implementer. No separate team approval or workstream-owner assignment is required. Cursor is an implementation assistant, not an approver.

## 14. Current readiness reconciliation after CA-01 decision — 2026-12-18

This section supersedes readiness wording in §§1, 11 and 12 only where it conflicts with the latest CA-01/CA-02 evidence register. It does not weaken any runtime acceptance criterion.

### Confirmed for the bounded identity/mapping slice

- The Project Owner accepted the missing `20261012120000_access_waitlist` remote ledger row as a historical exception. No repair or production mutation is authorized; the tracked migration must not be replayed.
- Remote inventory confirmed the current `coach_entities` JSONB surface and the coexistence of normalized Coach tables.
- Repository review confirms the inspected Flutter Customer, workout, measurement, note, maximal and custom-exercise paths use `CoachEntitiesRemote` / `coach_entities`; the tracked migration set does not define the normalized tables.
- The normalized tables' external consumers and provenance remain unknown. The first Coach–Athlete slice must preserve both persistence surfaces and must not read/write, migrate, delete, consolidate or alter their grants/RLS.
- PD-UX-01–PD-UX-08 are the normative approved product behavior. The logical invitation, identity, mapping, block, relationship, transaction, lock-order, idempotency, privacy and verification contract in §§2–10 is complete.

### Explicit first-slice scope boundary

The first identity/mapping foundation introduces only the AthleteProfile identity shell needed to bind a verified Auth user, explicit Customer mapping, Pending invitation, and Coach–Athlete relationship. It does not introduce AthleteProfile personal attributes, CoachProfile fields, measurement catalogue, goals, preferences, media or deletion workflows. Those remain governed by their respective P2/P3 contracts and must not be inferred from local legacy fields.

The existing Customer is resolved through the authenticated Coach's `coach_entities` Customer row. No relational FK is assumed to a JSONB entity. Pending invitations preserve immutable Coach + Customer identifiers and are not cascade-deleted with the Customer.

### Current readiness classification

| Dimension | Current status | Decision |
|---|---|---|
| Product decisions PD-UX-01–08 | Approved | No remaining product ambiguity for this lifecycle |
| CA-03/CA-04 logical contract | Complete | Normative implementation specification |
| CA-01 waitlist ledger disposition | Closed by accepted exception | No remote repair; no SQL replay |
| CA-01 current Flutter persistence path | Confirmed in repository | Use `coach_entities`; preserve normalized tables |
| CA-01 normalized external consumers/provenance | Open, separate investigation | No normalized-table mutation or ACL/RLS change |
| CA-02 runtime/replay/RLS/concurrency evidence | Not run / Blocked | Mandatory before executable migration acceptance/deployment |
| Physical DDL, RPC signatures, grants/RLS | Not final | Must be designed from this contract and validated before migration |
| Release/operations gates D-05/D-07/D-09/D-10 | Deferred to affected activation/release scope | Do not infer approval or numeric values |

**Readiness decision:** CA-03/CA-04 are **READY FOR IMPLEMENTATION DESIGN / TASK BREAKDOWN**, not READY FOR DATABASE IMPLEMENTATION, READY FOR MIGRATION or READY FOR RELEASE. The physical schema/RPC package may be prepared as a non-executable review artifact, but no migration may be accepted or deployed until CA-02 runtime evidence, Auth canonicalization proof, physical PostgreSQL validation and required security tests are available.

No implementation, migration, test execution or remote mutation is authorized by this status reconciliation.

### Physical design handover

The non-executable physical design proposal is now documented in **`docs/coach-athlete-ca03-ca04-physical-design-proposal.md`**. It translates the logical aggregates into proposed tables, constraints, RPC boundaries, RLS/grants and migration order, while preserving unresolved Auth deletion and runtime-specific items as explicit gates. It supersedes the obsolete first-draft table shape only as a review proposal; it is not final DDL or permission to implement.

## 15. CA-02 execution route update — 2026-12-18

The earlier local-host/hosted-project limitation is superseded by the GitHub Actions route in CA-02 §15. The repository's existing GitHub Actions platform can host an ephemeral local Supabase stack without local Docker or a hosted Supabase project.

CA-02 runtime tests remain **Not run** because the dedicated database workflow, CLI pin, executable suites and concurrency harness have not yet been implemented. This is now a CI/test-infrastructure implementation prerequisite rather than a need for additional hosted infrastructure. The database migration gate remains closed until the workflow produces clean replay, Auth, RLS and independent-session concurrency evidence.

## 16. RTI physical implementation package — 2026-12-18

The detailed physical target is now defined in **`docs/coach-athlete-ca03-ca04-rti-implementation-package.md`**. This section supersedes the earlier readiness label in §§1 and 14 only where those sections state that the physical schema/RPC contract has yet to be prepared.

The RTI package specifies:
- AthleteProfile, mapping, invitation and relationship table fields, keys, FKs, partial uniqueness and invitation state CHECKs;
- Auth deletion fail-closed disposition (`ON DELETE RESTRICT`), current verified-email source and exact normalization;
- Customer row-lock semantics using the invitation's immutable inviting Coach ID during acceptance;
- advisory-lock key derivation and command-specific global lock order;
- dedicated audit/idempotency/outbox persistence and encrypted delivery-token handling;
- RPC input/behavior/result contracts, RLS/grants and function-owner boundary;
- migration sequence, bounded RTI-01–RTI-10 backlog, acceptance criteria and Cursor handover.

**Readiness:** The implementation specification is prepared for Project Owner review. The Project Owner must accept the physical choices and complete the self-review in RTI package §13 before the bounded slice is labelled READY FOR IMPLEMENTATION. CA-02 runtime, Auth, Vault/pgcrypto, RLS/grants and independent-session concurrency evidence remain mandatory before database-change acceptance/deployment. No executable SQL or runtime proof is included in this package.
## 17. PD-UX-08 block enforcement

PD-UX-08 is approved and normative. A block prevents a new relationship but does not revoke an existing relationship. If an exact Coach/Customer mapping identifies the target AthleteProfile, invitation creation checks the block before creating/delivering the invitation and returns a generic unavailable outcome when blocked. If no mapping exists, the server must not resolve an AthleteProfile by recipient email; a Pending invitation may be created. Verified acceptance resolves the profile only by Auth user ID, checks the block before mapping/relationship writes, and invalidates the same-email Pending group with reason `coach_blocked` if blocked. No block existence or profile identity is disclosed to the Coach.

From a verified Pending invitation, the invitee may invoke the block command only when an AthleteProfile is already linked to `auth.uid()`. The server derives the Coach from the immutable invitation, invalidates Pending invitations for the same Coach and normalized recipient email, and creates no profile as a side effect. A first-time invitee without a profile may reject instead. No unblock command, block-list projection or unblock UI is included in MVP; unblock behavior requires a separate product decision. Block persistence and the block command are part of the bounded implementation package in `docs/coach-athlete-ca03-ca04-rti-implementation-package.md`. Relationship revocation/freeze/archive remains downstream CA-08 scope.
## 18. Verification status — 2026-12-26

The §9 catalogue (ID-016–ID-039) together with INV-022/INV-023, IDEM-001–004 and SEC-001–009 is now executable on the pinned disposable runtime; mapping, results and open defects are in `coach-athlete-ca03-ca04-verification-matrix.md`. Cases are no longer "Designed — not run": each is Pass, Partial, Blocked or Not Run as recorded there. Defects D-1–D-5 found by the suites (idempotent replay of terminal acceptance/block outcomes, success outbox intent, audit on committed rejections, archive refusal outcome `relationship_must_be_revoked_first`, unknown-mapping reactivation disclosure) were corrected with Product Owner approval and verified on the pinned disposable runtime; every mandatory CA34 suite now passes. The §10 items that depend on hosted parity (remote drift reconciliation) and on the external gates in §11 remain open. This section records status only; it does not change §§2–10.
