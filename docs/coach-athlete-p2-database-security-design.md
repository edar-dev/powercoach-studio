# Coach–Athlete — P2 Database & Security Design

**Status:** Design review draft  
**Scope:** Design and specification only; no SQL execution or schema changes.  
**Inputs:** `coach-athlete-experience.md`, `sql/coach-athlete-schema-review.sql`, `sql/coach-athlete-security-rpc-review.md`, M0 and M1 preparation reports.

## 1. Design principles

- `public.coach_entities` remains owner-only and unchanged.
- New collaboration data uses normalized relational tables.
- `Customer` is a private Coach-owned record; `AthleteProfile` is a distinct global identity.
- Mapping is explicit, never inferred from email or matching names.
- Auth identity is not authorization. PostgreSQL/RLS remains the data boundary.
- State transitions spanning multiple records are atomic server-side commands.
- Immutable publications and completed execution history remain historically stable.
- Legacy data is not upgraded by inventing missing facts.

## 2. Proposed domain aggregates

| Aggregate | Proposed relations | Owner / scope | Notes |
|---|---|---|---|
| Athlete identity | `athlete_profiles` | Global profile, optional Auth user | Profile may predate account creation |
| Coach mapping | `coach_customer_athlete_mappings` | One Coach | Explicit link to existing Customer ID |
| Invitation | `coach_athlete_invitations` | Coach + target AthleteProfile | Token hash only; 7-day server-side expiry |
| Relationship | `coach_athlete_relationships` | Coach + AthleteProfile | Active/Revoked; one active Coach per Athlete |
| Block | `athlete_coach_blocks` | AthleteProfile + Coach | Prevents future invitations; does not revoke active link |
| Publication | `workout_publications` | One relationship/Athlete | Immutable prescription snapshot with versions |
| Publication media | `workout_publication_media` | Publication | Exact immutable private object revision |
| Execution | `workout_executions` | Athlete + publication/session | Separate aggregate from prescription |
| Execution exercise/set | `workout_execution_exercises`, `workout_execution_sets` | Execution | Performed facts only |
| Execution revision | `workout_execution_revisions` | Completed execution | Append-only correction history |
| Notification | `user_notifications`, `notification_outbox` | Recipient/event | In-app inbox and asynchronous delivery |
| Audit/idempotency | `coach_athlete_audit_events`, `operation_idempotency` | Actor/event | Technical audit and safe retries |

The table names above are proposal names from the current DDL draft, not deployed objects.

## 3. Relationship and identity invariants

1. A profile may exist without an Auth account; `user_id` is nullable.
2. One Auth user is associated with at most one AthleteProfile.
3. A Coach may map only a Customer record owned by that Coach and not soft-deleted.
4. A mapping is unique per Coach + Customer ID; one Coach may not create duplicate mapping rows for the same Customer.
5. A single AthleteProfile has at most one Active Coach relationship at a time.
6. A user may have both Coach and Athlete capabilities.
7. Self-relations are rejected by comparing Coach Auth user ID with the linked AthleteProfile Auth user ID.
8. The first valid invitation acceptance atomically activates one relationship and invalidates competing Pending invitations.
9. Revoked relationships are terminal. Reconnection requires a new invitation.
10. Athlete blocking prevents new invitations and does not silently revoke an existing relationship.

## 4. Invitation invariants

- Acceptance requires an authenticated user with verified email matching the normalized recipient email, case-insensitively.
- Expiry is enforced server-side at seven days.
- Coach may revoke a Pending invitation; the token becomes invalid immediately.
- Athlete may reject a Pending invitation.
- Multiple Pending invitations from different Coaches may coexist while no Active relationship exists.
- A Coach/mapping pair may have at most one Pending invitation.
- A stale Pending invitation must be transitioned to Expired before a replacement is created.
- An Active relationship blocks new invitation creation and acceptance; stale competing Pending invitations are invalidated.
- A revoked relationship does not revive an old invitation.
- Token material must never be returned in general list/read queries or written to logs; only a cryptographic token hash is persisted.

## 5. Publication invariants

- One publication targets one Athlete through one relationship.
- One source plan may be reused for separate Athlete publications.
- A publication stores a full immutable snapshot of the prescription.
- Source-plan edits do not mutate a published snapshot.
- Republishing creates a new version and supersedes the prior current version atomically.
- Existing executions remain tied to their exact publication version.
- New starts are blocked on superseded or withdrawn publications and outside optional start/end dates.
- Existing InProgress execution may continue after withdrawal/supersession while the relationship remains Active.
- Relationship revocation takes precedence and freezes InProgress execution.
- Media references identify immutable private object revisions; object keys are never reused and signed URLs are short-lived.

## 6. Execution invariants

- Execution is created only on explicit start.
- At most one non-frozen InProgress execution exists per Athlete + publication + logical session.
- Resume returns the existing InProgress execution; it does not create a duplicate.
- Lifecycle: InProgress, Completed, Abandoned. Frozen is a separate access/freeze marker, not a lifecycle status.
- Abandoned execution is retained and cannot resume or complete.
- Completion requires every exercise to be Completed or Skipped.
- Performed set rows only: reps positive integer; load optional and non-negative with explicit kg/lb; RPE optional 0–10 in 0.5 increments; no RIR.
- Missing load is not zero. Volume is grouped by unit.
- Extra exercises belong only to the execution and obey the same status/set rules.
- Completed execution is immutable except append-only correction revisions.
- Revocation atomically freezes InProgress executions; Athlete becomes read-only and former Coach loses access to personal/execution data.

## 7. Access-control matrix (policy intent)

| Resource | Anonymous | Coach owner | Linked Athlete | Unrelated user | Worker |
|---|---|---|---|---|---|
| AthleteProfile | Deny | Minimum required via mapping/relationship | Own profile only | Deny | Narrow operational need only |
| Customer payload in `coach_entities` | Deny | Existing owner-only behavior | Deny | Deny | No broad access |
| Mapping | Deny | Own mapping only | No Customer data; relationship-derived minimum only | Deny | No general access |
| Invitation | Deny | Own invitation management | Invitations addressed to verified account only | Deny | Delivery payload only |
| Relationship | Deny | Own active/revoked relationship | Own relationship | Deny | No general access |
| Publication | Deny | Own publication while relationship access allows | Own linked publication/history | Deny | Media/notification tasks only |
| Execution | Deny | Read while relationship Active; no mutation | Own execution while allowed | Deny | No general access |
| Execution revisions | Deny | Read while relationship Active | Own history | Deny | Deny |
| Notifications | Deny | Own inbox | Own inbox | Deny | Insert/delivery via narrow worker contract |
| Audit | Deny | No general table access | No general table access | Deny | Restricted operational access |

This matrix is the intended policy contract. Exact SQL policies and grants remain to be designed and later tested; the matrix does not claim that current draft DDL enforces these rules.

## 8. Transaction and concurrency contracts

| Operation | Coordination strategy required | Atomic effects |
|---|---|---|
| Create invitation | Lock AthleteProfile first; expire stale Pending; check Active relationship/block; enforce one Pending per mapping | Invitation + audit + email outbox intent |
| Accept invitation | Lock AthleteProfile before invitation; revalidate Auth identity/email/expiry | Accept invitation, create relationship, invalidate competing Pending, audit |
| Revoke relationship | Serialize against execution writes using relationship-first coordination | Revoke relationship and freeze all InProgress executions |
| Publish/re-publish | Lock stable relationship + source-plan coordination key | Allocate version, insert snapshot, supersede prior, enqueue notification |
| Start/resume execution | Lock publication/relationship and enforce partial unique invariant | Create or return one InProgress execution |
| Save/complete execution | Lock execution; check relationship active, not frozen, row version and state | Mutate execution aggregate atomically |
| Correct completed execution | Lock completed execution; validate target ownership and field allowlist | Append revision only |
| Claim outbox | Atomic claim with worker identity, lease token and expiry | Lease assignment; stale worker cannot acknowledge |

All commands derive actor identity from `auth.uid()` or a tightly constrained worker identity. Never accept a client-supplied actor ID as authority.

## 9. Critical design review findings

The current SQL is a review draft and must not be treated as implementation-ready until the following are resolved in the design:

### DB-01 — Mapping lifecycle and uniqueness
The draft has a permanent unique constraint on `(coach_user_id, customer_id)` and an `archived_at` field. Confirm whether an archived mapping is reactivated in place or whether a new mapping generation is permitted. The current uniqueness prevents creating a second historical mapping row for the same Coach/Customer. Preserve history without allowing ambiguous active mappings.

### DB-02 — One active mapping per Coach/Athlete
The approved product rule requires one active Customer mapping per Coach per Athlete account. The draft's uniqueness is on Coach + Customer ID, not on Coach + AthleteProfile among active mappings. Add a partial unique invariant or define a canonical mapping lifecycle that enforces the approved cardinality.

### DB-03 — Relationship/profile identity lifecycle
The draft uses `ON DELETE SET NULL` for AthleteProfile.user_id. Confirm the expected behavior when an Auth account is deleted, recreated or linked to an existing profile. Do not treat email as a recovery identity. Retention and relinking must align with D-05.

### DB-04 — Composite FK and redundant uniqueness
Review whether `unique(id, user_id)` on AthleteProfile is required for downstream references and whether it is meaningful when user_id is nullable. Remove redundant constraints unless a composite FK genuinely depends on them. Validate PostgreSQL semantics in a later implementation environment.

### DB-05 — Frozen execution uniqueness
The partial unique index excludes frozen InProgress rows, allowing another InProgress row for the same Athlete/publication/session after revocation. This may be correct only if the relationship is revoked and a future new relationship/publication has a distinct identity. Define the exact key and whether a frozen execution can coexist with a new relationship generation without creating ambiguous history.

### DB-06 — Publication immutability
The table check constraints validate status combinations but do not prevent updates to snapshot, version, source_plan_id, media references or publication ownership. Specify immutable-column enforcement and the only permitted lifecycle updates (Published→Superseded/Withdrawn).

### DB-07 — Execution child invariants
The draft's set table requires reps > 0 but cannot alone enforce that Pending/Skipped exercises have no sets or that a set belongs to an execution under an active relationship. Specify parent-locking RPC checks and, where useful, defensive triggers.

### DB-08 — Revision target integrity
The polymorphic `target_type/target_id` has no FK to the target exercise/set. Define a strict target ownership and field-path allowlist validated against the same execution, plus append-only permissions.

### DB-09 — Outbox terminal and retry semantics
The draft has Pending/Processing/Sent/Failed. Define when Failed is terminal, maximum attempts, retry schedule, dead-letter visibility and manual redrive policy. These are operational design choices; do not invent provider-specific guarantees.

### DB-10 — Privacy classification and deletion graph
Classify direct identifiers, invitation metadata, snapshots, execution facts, audit metadata and media. Define deletion/anonymization dependencies and legal holds without inventing retention periods. D-05 remains an external approval.

### DB-11 — In-app notification scope
The product baseline includes in-app invitation and publication notifications. Specify exactly which actor receives each event, what minimal payload is stored, and how the notification remains safe after revocation or resource withdrawal.

### DB-12 — Media source and attachment contract
The approved publication design includes private immutable media object revisions, non-reused object keys and short-lived signed URLs. The repository inspection found no existing custom-exercise media field/path, so the design must specify which publication assets can be attached, how Coach-owned source media is selected or uploaded, allowed media types/size constraints, metadata and exact revision binding. This is a technical/product-detail gap within the approved media direction, not a reason to drop the approved privacy and immutability requirements.

## 10. Database verification catalogue for later implementation

The future database test plan must include:
- Anonymous and unrelated user cannot enumerate any Coach–Athlete records.
- Coach A cannot read or mutate Coach B's mapping, invitation, relationship, publication or execution.
- Athlete can read only own profile, invitations and relationship-scoped resources.
- Customer payload remains owner-only through existing `coach_entities`.
- Verified-email mismatch, unverified email, self-invite, blocked Coach, expired/revoked/rejected/invalidated invitation are rejected.
- Competing invitation acceptance yields at most one Active relationship.
- Duplicate active Coach/Athlete mapping is rejected.
- Relationship revocation serializes with execution save/complete and freezes all InProgress executions.
- Publication snapshots cannot be mutated; concurrent republish creates one ordered version sequence.
- Withdrawn/superseded publication blocks new starts but permits existing InProgress continuation while relationship Active.
- Concurrent start cannot create duplicate InProgress execution.
- Invalid reps/load/unit/RPE and invalid exercise/set combinations are rejected.
- Completed execution changes only through append-only, correctly scoped revisions.
- Outbox expired lease can be reclaimed; stale lease token cannot acknowledge work.
- Notification deduplication is stable per recipient/event.

## 11. P2 open decision and issue register

| ID | Topic | Type | Status / next action |
|---|---|---|---|
| DB-01–DB-11 | Schema integrity issues above | Technical design | Resolve in P2; no product behavior inferred |
| DB-12 | Publication media source/attachment contract | Design gap | Preserve approved private immutable media direction; specify supported source and attachment metadata |
| EXT-01 | Remote Supabase parity | External evidence | Unverified; not a design blocker |
| EXT-02 | PostgreSQL/Supabase runtime | External evidence | Unverified; no executable validation claim |
| EXT-03 | D-05 retention approval | Legal/privacy | External production gate |

## 12. P2 exit checklist

- [ ] Resolve or explicitly disposition DB-01–DB-12.
- [ ] Complete entity/data dictionary and cardinality diagram.
- [ ] Complete table-level ownership and sensitivity classification.
- [ ] Complete authorization matrix and policy intent for every table.
- [ ] Complete RPC command/transaction/locking catalogue.
- [ ] Complete constraints/indexes catalogue.
- [ ] Complete negative and concurrency test catalogue.
- [ ] Cross-check every rule against requirement IDs and decision register.
- [ ] Record all remaining external gates without representing them as passed.

P2 is a design phase only. SQL in the existing review file remains a proposal and must not be applied as part of this phase.
