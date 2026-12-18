# Coach–Athlete SQL security and RPC design

**Status:** Review draft. No SQL from this document has been applied.
**Parent schema:** [coach-athlete-schema-review.sql](./coach-athlete-schema-review.sql)
**Scope:** RLS boundary, RPC transaction contracts, immutable records, concurrency and database test plan.

## 1. Security model

The Flutter client uses the Supabase anon key and the signed-in user's JWT. It never receives the service-role key. Authentication establishes the actor; it does not establish access to a Coach/Athlete resource.

All tables introduced by the schema proposal must:
- have RLS enabled;
- revoke all privileges from `anon`;
- revoke direct `INSERT`, `UPDATE`, and `DELETE` from `authenticated` unless a specific read-state update is explicitly approved;
- grant only the minimum `SELECT` privileges needed by the client;
- expose mutations through narrowly scoped PostgreSQL functions;
- use `auth.uid()` as the only actor identity source.

`coach_entities` remains unchanged and owner-only. Customer ownership is checked server-side using the tuple `(user_id = auth.uid(), type = 'customer', id = customer_id, deleted = false)`.

## 2. Authorization helper functions

The implementation should provide small, non-overloaded helpers with fixed `search_path = pg_catalog, public, auth`, explicit owner, and `EXECUTE` granted only to the required roles.

| Helper | Required predicate |
|---|---|
| `is_relationship_party(relationship_id)` | `auth.uid()` is the relationship Coach or the linked AthleteProfile.user_id |
| `is_active_relationship_party(relationship_id)` | Party predicate plus relationship.status = active |
| `can_read_execution(execution_id)` | Athlete owns profile, or Coach is party and relationship is active |
| `can_write_execution(execution_id)` | Athlete owns profile, relationship active, execution in_progress |
| `can_read_publication(publication_id)` | Athlete owns profile and publication belongs to own history, or Coach owns it |
| `can_manage_invitation(invitation_id)` | auth.uid() = invitation.coach_user_id |
| `can_accept_invitation(invitation_id)` | Recipient email matches verified Auth email; evaluated inside acceptance RPC, not as broad table SELECT |

Do not create a generic helper that takes arbitrary user IDs and returns authorization for them. Helpers must derive the caller from `auth.uid()`.

## 3. RLS policy baseline

### 3.1 Athlete profiles
- Athlete: read/update only the profile linked to `auth.uid()`; profile identity linkage is not client-updatable.
- Coach: no direct profile enumeration. RPC may return the minimal profile reference needed for an invitation or relationship.
- No direct profile insert or user_id update by authenticated clients.

### 3.2 Customer mappings
- Coach: read only rows where `coach_user_id = auth.uid()`.
- Athlete: no access to mappings or Customer IDs.
- All writes through RPC after verifying the legacy Customer row in `coach_entities`.

### 3.3 Invitations
- Coach: read/manage invitations where `coach_user_id = auth.uid()`.
- Athlete: do not grant broad SELECT by email. Provide a narrow RPC that returns only invitations matching the verified Auth email and exposes no token hash.
- Other accounts: no access.
- Token hash, recipient email, message, mapping and ownership fields immutable after creation. State transitions only through RPC.

### 3.4 Relationships and blocks
- Coach: read own relationship history and administrative metadata.
- Athlete: read own relationship history and manage own blocks.
- Both parties may request revocation through RPC.
- Relationship status and revocation metadata are not directly writable.
- Blocks are private to the athlete; a blocked Coach must not be able to enumerate block records.

### 3.5 Publications
- Coach: read/manage own publications only while the relationship owner matches.
- Athlete: read publications assigned to own profile, including historical snapshots retained for their own execution/history.
- A revoked relationship does not grant the former Coach access to athlete execution data. The Coach's own publication snapshot remains accessible as Coach-owned data.
- Snapshot, source plan identity, relationship, athlete and version are immutable. Only the status/withdrawn timestamp may change through the withdrawal RPC.

### 3.6 Executions and revisions
- Athlete: read own executions; write only own InProgress execution through RPC; create revisions for own Completed executions.
- Active Coach: read execution and revisions while relationship is Active; never write execution content.
- Revoked Coach: no read access to execution or revision tables, including historical rows.
- Execution with `frozen_at`: athlete read-only; former Coach denied.
- No direct authenticated insert/update/delete.

### 3.7 Notifications, audit, idempotency and outbox
- Notifications: recipient-only SELECT and read-state update through a narrow RPC.
- Audit: no general client access. Expose purpose-specific, filtered history queries through RPC if required by product.
- Idempotency: no direct table access.
- Outbox: service worker only; never grant authenticated or anon access. Processing rows require lease ownership and expiry fields; expired leases must be reclaimable.

## 4. Critical RPC contracts

All functions below are SECURITY DEFINER only where necessary, owned by a dedicated non-login database role where supported, use a fixed search_path, validate `auth.uid()`, and explicitly revoke PUBLIC execution before granting to authenticated. They must not accept actor_user_id as an argument.

| RPC | Input contract | Transactional behavior | Output |
|---|---|---|---|
| `create_coach_athlete_invitation` | customer_id, recipient_email, optional message, idempotency_key | Verify Customer ownership/type/not-deleted; persist immutable recipient and `lower(trim(email))`; serialize on normalized-email and Coach/Customer coordination keys; enforce one Pending per Coach/Customer; apply no-self/block/Active-relationship checks only where identity is already explicitly known; expire stale Pending rows for this Customer context; create token hash and outbox events | invitation_id and one-time raw token only for delivery workflow; never expose token_hash |
| `list_my_invitation_inbox` | cursor/limit | Read Auth verified email from server-side Auth context; return matching non-secret invitation fields | Paginated minimal invitation records |
| `revoke_coach_athlete_invitation` | invitation_id, idempotency_key | Lock invitation; require owner and Pending; set Revoked; invalidate token by terminal state | Updated state |
| `reject_coach_athlete_invitation` | invitation_id, idempotency_key | Lock invitation; verify recipient against verified Auth email; require Pending and unexpired | Updated state |
| `accept_coach_athlete_invitation` | invitation_id, raw_token, idempotency_key | Verify current Auth email/confirmation; serialize by normalized recipient-email key then Auth-user/profile key; lock winning and same-email Pending invitations in deterministic order; compare token hash; revalidate immutable Coach-owned Customer context (exists, correct type, still owned and not deleted); reuse profile linked to `auth.uid()` or create/link exactly one; reject self/block/Active relationship; create the Customer mapping now (no mapping exists while Pending, per PD-UX-05), create Active relationship; mark winner Accepted and same-email competitors Invalidated atomically | relationship_id and minimal relationship summary |
| `revoke_coach_athlete_relationship` | relationship_id, idempotency_key | Lock relationship; require Coach or linked Athlete; set Revoked; freeze all InProgress executions in same transaction | Revoked relationship summary |
| `set_athlete_coach_block` | coach_user_id, blocked boolean | Require AthleteProfile.user_id = auth.uid(); insert/remove active block; does not revoke current relationship | Current block state |
| `create_workout_publication` | relationship_id, source_plan_id, date window, idempotency_key | Lock active relationship; verify Coach owns source plan in coach_entities; resolve all snapshot references; allocate next version under lock; atomically transition the prior current Published version to Superseded and link it to the new version; insert immutable snapshot/media references; emit event/outbox | publication_id and version |
| `withdraw_workout_publication` | publication_id, idempotency_key | Lock publication; require owner; mark Withdrawn; do not silently mutate InProgress executions | Updated publication state |
| `start_workout_execution` | publication_id, session_key, idempotency_key | Lock/validate relationship and publication; if an InProgress execution already exists, return it for resume even if the publication was subsequently Withdrawn/Superseded; otherwise require Active relationship, Published status and valid date window before insert; rely on partial unique index for concurrent start | Existing or newly created execution |
| `save_workout_execution` | execution_id, expected_row_version, execution payload, idempotency_key | Lock execution; require athlete owner, active relationship, InProgress; validate payload; update atomically and increment row_version | New row_version |
| `complete_workout_execution` | execution_id, expected_row_version, idempotency_key | Lock execution; validate each exercise Completed/Skipped and reps on each performed set; require active relationship; transition to Completed | Completion timestamp and row_version |
| `abandon_workout_execution` | execution_id, expected_row_version, idempotency_key | Lock execution; require owner and InProgress; transition to Abandoned | Updated state |
| `revise_completed_execution` | execution_id, target_type, target_id, field_path, new_value, reason, idempotency_key | Lock Completed execution; require athlete owner; verify target belongs to execution; append immutable revision with next sequence | Revision id and sequence |
| `archive_coach_athlete_relationship` | relationship_id | Require Coach party and Revoked state; set administrative archive metadata only | Archive state |

### 4.1 Invitation acceptance locking order

Use a deterministic lock order to reduce deadlocks:
1. Lock the `athlete_profiles` coordination row.
2. Lock the invitation row.
3. Re-read and validate invitation status, expiry and token. If expired, transition it to Expired and return a typed expiry result without linking the profile; do not raise an exception that rolls back the transition.
4. Verify `auth.uid()`, `auth.users.email_confirmed_at`, and case-insensitive email match.
5. Check self-relation and active block.
6. Insert relationship. The partial unique index is the final concurrency guard.
7. Mark the accepted invitation and invalidate all other Pending invitations for the same AthleteProfile.
8. Insert audit and outbox events.
9. Commit.

If two different Coach invitations are accepted concurrently, the unique active-relationship index allows only one transaction to commit. The losing transaction must return a typed conflict and must not partially link the profile or consume the invitation.

### 4.2 Revocation locking order

1. Lock relationship row.
2. Verify actor is its Coach or linked Athlete.
3. Lock all InProgress executions for that relationship in stable ID order.
4. Set relationship Revoked and set `frozen_at` on every affected InProgress execution. Do not change the execution lifecycle status.
5. Insert audit event.
6. Commit.

Every execution save/completion RPC must lock and re-check the relationship within the same transaction. This serializes revocation against writes: either the write commits before revocation, or it observes the revoked relationship and fails.

### 4.3 Idempotency contract

For every mutating RPC:
- Key scope is `(auth.uid(), operation_name, idempotency_key)`.
- Store SHA-256 of canonicalized request arguments.
- Same key + same hash returns the original completed response.
- Same key + different hash returns `IDEMPOTENCY_KEY_REUSED`.
- An incomplete in-flight record is locked; concurrent duplicates wait or return a retryable in-progress result.
- If an operation must persist a terminal state while reporting a domain conflict (for example, transition an expired invitation to Expired), return a typed result from the RPC rather than raising an exception that would roll back the state transition.
- Idempotency response must contain only data the caller is still authorized to receive. Re-check current authorization before replaying sensitive payloads.

## 5. Immutable data enforcement

Use triggers as defense in depth, alongside RPC-only write grants:
- Invitation: immutable `coach_user_id`, `mapping_id`, `athlete_profile_id`, recipient email, message, token hash, created_at and expires_at.
- Publication: immutable relationship/owner/athlete/source plan/version/snapshot/schema version/published_at/date window. Permit only status transition Published -> Withdrawn and set withdrawn_at once.
- Revision and audit: reject UPDATE and DELETE for all roles used by application operations.
- Execution: reject mutation after Completed, Abandoned or when `frozen_at` is set; only the Athlete's revision RPC may add corrections to Completed data.
- Media reference: immutable after publication is finalized.

A trigger cannot replace authorization. It only prevents accidental or unauthorized mutation after a write has already passed the access boundary.

## 6. Database test plan

Use pgTAP or SQL integration tests on a local Supabase stack. Tests must run with at least:
- Coach A;
- Coach B;
- Athlete X;
- Athlete Y;
- dual-capability account;
- anonymous role;
- privileged worker role.

Required assertions:
1. Each Coach can read only own mappings, invitations and publications.
2. Athlete X cannot enumerate Athlete Y's profile, invitations, publications, executions or revisions.
3. Coach A loses execution and revision SELECT immediately after relationship revocation.
4. Coach A retains own source plan/publication and relationship administrative history after revocation.
5. A verified email mismatch and an unverified email both fail invitation acceptance.
6. A raw token cannot be reused after acceptance, revocation, expiry or invalidation.
7. Self-relations fail even if a separate profile UUID is used.
8. A blocked Coach cannot create or complete acceptance of a new invitation.
9. Pending invitations from different Coaches may coexist; same-normalized-email invitations are the competing group and are invalidated atomically on successful acceptance.
10. Same Coach cannot create two Pending invitations for one owned Customer context.
11. Two concurrent starts for same publication/session produce at most one InProgress execution.
12. Duplicate idempotency key with same request replays; different request hash fails.
13. Revocation racing with save/complete never allows a write after revocation commits.
14. Completed execution direct mutation fails; valid revision append succeeds; old revision cannot be updated/deleted.
15. Publication snapshot remains byte-for-byte unchanged after source plan/custom exercise changes.
16. Withdrawn or Superseded publication blocks new starts; an existing InProgress execution can resume/save/complete while the relationship remains Active. Relationship revocation freezes it.
17. Notification delivery retries do not duplicate logical notifications.
18. Audit and notification payloads contain no actual set/reps/load/RPE/personal notes.
19. Authenticated client cannot read/write outbox or idempotency tables directly.
20. All tables have RLS enabled and anon privileges revoked.
21. An expired Pending invitation is transitioned to Expired before a replacement is inserted; acceptance of an expired invitation persists Expired without linking the profile.
22. Concurrent create-invitation calls for the same Coach/Customer context produce one Pending invitation; concurrent same-email invitation creation/acceptance is serialized on the normalized-email coordination key, not an AthleteProfile-first lock.
23. Concurrent acceptances from different Coaches produce exactly one Active relationship; losing invitations cannot later become acceptable.
24. A worker crash after claiming an outbox row is recovered after lease expiry; stale lease tokens cannot acknowledge or reschedule the row.
25. Repeated dispatch creates one in-app notification per recipient/event and one channel intent per event/recipient/channel.
26. Pending or Skipped exercises cannot contain performed sets; Completed exercises may contain zero or more performed sets; every performed set has positive repetitions.
27. A revision cannot target an exercise/set from another execution; non-allowlisted field paths are rejected.
28. Publication supersession links only publications for the same relationship/AthleteProfile and concurrent publishing allocates unique versions.
29. Stale idempotency replay after relationship revocation does not disclose data the caller is no longer authorized to read.

## 7. Known design corrections before executable migrations

The schema draft is not yet a production migration. Before applying it:
- Composite invitation integrity is now represented in the schema draft: invitations expose `(id, coach_user_id, athlete_profile_id, mapping_id)` as a unique key and relationships reference that tuple. Keep a regression test for cross-owner/profile/mapping mismatch.
- Add a no-self constraint trigger or enforce the rule exclusively in RPC; the check must compare Coach Auth UUID to `athlete_profiles.user_id`, not profile UUID.
- Add `updated_at` triggers where applicable.
- Add a unique normalized profile identity invariant for linked Auth users (already partly provided by `athlete_profiles.user_id UNIQUE`).
- RIR has been removed from the schema draft. The approved execution baseline records actual RPE; do not reintroduce RIR without an explicit product decision.
- Define media bucket/version retention and private Storage policies.
- Add explicit cleanup/retention jobs only after retention policy is approved.
- Keep execution child-row writes behind RPCs that lock and authorize the parent execution; the draft intentionally does not grant clients direct child-table writes.
- Block/unblock history uses stable row IDs and a partial unique index for one active block per AthleteProfile/Coach pair.
- Validate all SQL against the exact Supabase/PostgreSQL version and run migration rollback/restore tests.

## 8. Open product/architecture decisions

- **D-01:** resolved in the product refinement baseline. An existing InProgress execution may continue after publication withdrawal/supersession while the relationship remains Active; withdrawal/supersession blocks new starts. Relationship revocation sets `frozen_at` and blocks further writes.
- **D-08:** resolved as an architectural direction in the product refinement baseline: PostgreSQL constraints/indexes + RLS + narrow transactional RPCs for domain state changes + server-side Edge Functions/workers for email and asynchronous external effects. Exact function signatures and deployment packaging remain implementation details.
- Privacy retention/deletion periods and operational RPO/RTO remain separate decisions.

## 9. Implementation sequence and release gates

The next implementation increment must be split into independently reviewable migrations. Do not combine the entire domain into one migration.

| Order | Migration unit | Required contents | Exit gate |
|---|---|---|---|
| 1 | Identity and legacy mapping | AthleteProfile, Coach/Customer mapping, owner verification helper | Auth identity uniqueness, no automatic Customer conversion, legacy Customer ownership tests |
| 2 | Invitations and relationships | Invitation, relationship, block history, composite FKs, partial unique indexes | Email verification, token lifecycle, no-self, one-active-Coach and concurrent acceptance tests |
| 3 | Publications | Immutable snapshots, versions, media object version references | Snapshot immutability, relationship ownership and date-window tests |
| 4 | Executions | Execution aggregate, child exercises/sets, revisions, concurrency constraints | Single InProgress, completion validation, revision append-only and revocation race tests |
| 5 | Notifications and operations | Inbox, audit, idempotency, outbox | Least-privilege grants, deduplication, retry and payload minimization tests |
| 6 | Authorization and RPC | RLS, helper functions, mutation RPCs, immutable triggers | Full role-matrix pgTAP suite and SECURITY DEFINER review |

### Migration engineering constraints

- Each migration must be additive, transactional where PostgreSQL permits, and safe to re-run only where the migration framework supports that behavior. Do not disguise partial application with broad IF NOT EXISTS clauses that skip incompatible objects.
- Use explicit constraints and indexes with stable names. Verify catalog definitions in tests rather than assuming an object with the same name has the expected definition.
- Enable RLS and revoke table privileges in the same migration that introduces each table; never leave an intermediate deployable state with exposed tables. Migrations 1–5 must include deny-by-default RLS/grants for their new tables; migration 6 may add the reviewed purpose-specific policies and RPC surface, but must not be the first point at which RLS is enabled.
- Do not expose service-role credentials to Flutter. Worker-only access to the outbox must use server-side credentials or a narrowly scoped database role.
- Use separate local Supabase test identities and JWTs for Coach A, Coach B, Athlete X, Athlete Y, dual-capability user, anonymous role and worker role.
- Concurrency tests must use independent database sessions. A single SQL transaction cannot prove the acceptance/start/revocation race guarantees.
- Run the full migration chain against an empty local database and against a sanitized legacy-shaped database. Verify upgrade, rollback/restore procedure, and migration replay behavior before production consideration.
- No production migration, data backfill, or application cutover is authorized by this review document.

### Notification event/outbox ownership

The business transaction creates one logical event and its channel-specific delivery intents in notification_outbox. The in-app inbox row is created by the dispatcher after successful event processing, with event_id as the deduplication key. The dispatcher atomically claims eligible rows (for example, using `FOR UPDATE SKIP LOCKED`), writes `claimed_by`, a fresh `lease_token` and `lease_expires_at`, and acknowledges/retries only when the supplied lease token still matches. Expired Processing leases are reclaimable after worker crashes. Inbox insertion uses idempotent upsert on `(recipient_user_id, event_id)`; retries must not create duplicate inbox rows. Email delivery uses the same event identity and a separate channel row. Do not write both the inbox row and an in-app outbox row from independent code paths.

### Remaining external and operational gates

- D-05: privacy/legal approval of retention periods, purposes, lawful bases, deletion exceptions and backup propagation.
- D-07: numeric availability, latency, RPO and RTO targets after workload and infrastructure validation.
- D-09: concrete email provider/account/domain/sender configuration and production rate limits.
- D-10: numeric workload assumptions and infrastructure sizing based on rollout estimates and pilot telemetry.

D-01, D-02, D-03 and D-06 are resolved in Section 33 of the product baseline. D-08 is resolved as an architectural direction; exact signatures and deployment packaging remain implementation details. D-04 has an immutable private-object strategy; its retention lifecycle depends on D-05.


## 10. Refinement alignment — lifecycle and execution invariants

The schema and RPC implementation must follow the resolved refinement decisions in docs/coach-athlete-experience.md, Section 33.

### 10.1 Publication lifecycle

- Publication status is Published, Superseded or Withdrawn.
- Publishing a newer version atomically transitions the prior current Published version to Superseded and links it to the new version.
- Coach withdrawal transitions a Published version to Withdrawn.
- Both Superseded and Withdrawn publications reject new execution starts.
- An execution already InProgress against either publication remains bound to its immutable snapshot and may continue/save/complete while the relationship remains Active.
- Relationship revocation takes precedence and freezes all InProgress executions in the same transaction.
- Superseded/Withdrawn publication snapshots remain immutable and available as historical context subject to the applicable relationship/privacy rules.

### 10.2 Execution lifecycle and freeze marker

Execution lifecycle states are InProgress, Completed and Abandoned. Freeze is not a fourth lifecycle state.

- Revocation sets `frozen_at` on every InProgress execution for the relationship.
- A frozen execution remains InProgress for historical lifecycle reporting but is read-only and cannot be completed.
- The one-InProgress uniqueness constraint applies only to rows where status = InProgress and frozen_at IS NULL.
- The start RPC must independently verify relationship Active and publication status Published; the partial unique index is a concurrency backstop, not a substitute for authorization.
- A frozen execution cannot be resumed or modified, even if the Athlete later creates a new relationship with another Coach.

### 10.3 Execution set contract

- Persist performed sets only.
- reps is a positive integer.
- load is optional; when present it requires an explicit supported unit.
- Actual RPE is optional, 0–10 in half-point increments. RIR is excluded.
- Missing load is excluded from load-volume calculations, not treated as zero.
- Volume is grouped by unit unless an explicit deterministic conversion is applied.
- Extra exercises use the same Completed/Skipped classification and performed-set validation as prescribed exercises.

### 10.4 Invitation acceptance

When one Pending invitation is accepted, the same transaction invalidates every other Pending invitation with the same normalized recipient email. Different-address invitations are not presumed to belong to the same person; if later presented by an Auth user with an Active relationship, acceptance is rejected and cannot create a second relationship. Invitation creation may reject an Active relationship only where identity is already established through an explicit mapping; no profile lookup by email is permitted. A new relationship after revocation requires a new invitation.


### 10.5 Publication supersession transaction

Publication version allocation and supersession are one database transaction under a lock scoped to the Coach, source plan and AthleteProfile. The transaction creates the new immutable snapshot and changes the previous current Published publication to Superseded, setting superseded_at and superseded_by_publication_id. A Superseded or Withdrawn publication cannot create a new execution. Existing InProgress executions remain bound to their original publication and can be resumed/completed while the relationship remains Active. The supersession FK must prove that both publications belong to the same relationship and AthleteProfile.

### 10.6 Start/resume distinction

The start command has two paths:
1. If an InProgress, non-frozen execution already exists for the logical session, return that execution for resume. This is allowed after publication withdrawal or supersession because it does not create a new execution.
2. If no such execution exists, require relationship Active, publication Published, publication date window valid and session not superseded before creating the execution.

A frozen InProgress execution is never returned as resumable. It is returned only through the read/history contract in read-only form.


## 11. Cross-document review corrections

- Invitation and relationship lifecycles are separate. Invitation statuses include Pending, Accepted, Rejected, Revoked, Expired and Invalidated; relationship statuses are Active and Revoked.
- Pending invitations from different Coaches are allowed while no Active relationship exists; same-normalized-email invitations form the competing group and are invalidated atomically on successful acceptance.
- A Pending invitation references only immutable Coach-owned Customer context; no Customer→AthleteProfile mapping is created until verified acceptance (PD-UX-05).
- Create-invitation/accept-invitation serialize on the normalized recipient-email coordination key; acceptance additionally serializes on Auth-user/profile identity. The exact PostgreSQL lock primitive and final Customer/mapping/relationship row order require CA-01/CA-02 validation. Create-invitation expires stale Pending rows for the same Coach/Customer context before replacement; acceptance persists Expired before returning the expiry error.
- The seven-day expiry rule is enforced by server time in create/accept operations. A scheduled expiry worker may keep inbox state fresh but is not a correctness dependency.
- Revocation is represented by relationship status Revoked plus execution `frozen_at`; Frozen is not an execution status.
- Outbox Processing requires a claim owner, unique lease token and lease expiry. A worker can acknowledge or reschedule only with its current lease token; expired leases can be reclaimed.
- Tests must cover replacement invitation after expiry, concurrent invite creation/acceptance, worker crash after claim, lease expiry/reclaim and stale worker acknowledgement rejection.



## 12. CA-03/CA-04 RPC contract supersession

For invitation create/accept, AthleteProfile resolution, mapping lifecycle, lock ordering, idempotency and PD-UX-06/07 outcomes, **docs/coach-athlete-ca03-ca04-implementation-contract.md** is the normative specification and supersedes earlier provisional details in §§4.1 and 10.4 where they conflict.

Important corrections: Customer existence/type/deletion/ownership is validated before profile resolution; same-email Pending invitations are invalidated atomically both on successful acceptance and on the PD-UX-06/PD-UX-07 committed rejection outcomes; PD-UX-07 Active-relationship detection occurs only after resolving the Auth-linked AthleteProfile; Pending invitations do not reference mapping/Profile rows. The contract's global lock order is mandatory for all lifecycle commands. The SQL/RPC draft remains non-executable and unverified pending CA-01/CA-02.


## 12. CA-03/CA-04 RPC contract supersession

For invitation create/accept, AthleteProfile resolution, mapping lifecycle, lock ordering, idempotency and PD-UX-06/07 outcomes, **docs/coach-athlete-ca03-ca04-implementation-contract.md** is the normative specification and supersedes earlier provisional details in §§4.1 and 10.4 where they conflict.

Customer existence/type/deletion/ownership is validated before profile resolution; same-email Pending invitations are invalidated atomically both on successful acceptance and on PD-UX-06/PD-UX-07 committed rejection outcomes; PD-UX-07 Active-relationship detection occurs only after resolving the Auth-linked AthleteProfile; Pending invitations do not reference mapping/Profile rows. The contract's global lock order is mandatory for all lifecycle commands. The SQL/RPC draft remains non-executable and unverified pending CA-01/CA-02.
