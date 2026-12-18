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
| Block | `athlete_coach_blocks` | AthleteProfile + Coach | Prevents a new relationship; exact mapped target is blocked at invitation creation, unmapped target at verified acceptance; does not revoke active link |
| Publication | `workout_publications` | One relationship/Athlete | Immutable prescription snapshot with versions |
| Publication media | `workout_publication_media` | Publication | Exact immutable private object revision |
| Execution | `workout_executions` | Athlete + publication/session | Separate aggregate from prescription |
| Execution exercise/set | `workout_execution_exercises`, `workout_execution_sets` | Execution | Performed facts only |
| Execution revision | `workout_execution_revisions` | Completed execution | Append-only correction history |
| Notification | `user_notifications`, `notification_outbox` | Recipient/event | In-app inbox and asynchronous delivery |
| Profile | `athlete_profiles` plus profile attributes (physical profile and preferences as approved) | Athlete-owned | Current DDL contains identity shell only; profile data contract is missing |
| Goals | `relationship_goals`, `goal_proposals` (proposed) | Relationship | Goal lifecycle, athlete proposals and historical decisions |
| Measurements | `athlete_measurements`, `measurement_revisions` (proposed) | Athlete/author | Append-only corrections, logical voiding, units and provenance |
| Export/deletion | `data_export_jobs`, `athlete_deletion_requests` (proposed) | Athlete + worker | Asynchronous export and controlled deletion workflow |
| Feature activation | Server-side feature flag source (existing or new, to be inventoried) | Environment/account | Progressive activation; no UI-only gate |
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
10. Athlete blocking prevents a new relationship and does not silently revoke an existing relationship. When an exact mapping identifies the target, block at invitation creation; otherwise do not perform email-based profile lookup and enforce the block after Auth-linked profile resolution at acceptance (PD-UX-08).

## 4. Invitation invariants

- Acceptance requires an authenticated user with a currently verified email whose canonical value (`lower(trim(email))`) matches the immutable normalized invitation recipient.
- Expiry is enforced server-side at seven days.
- Coach may revoke a Pending invitation; the token becomes invalid immediately.
- Athlete may reject a Pending invitation.
- Multiple Pending invitations from different Coaches may coexist while no Active relationship exists.
- A Coach/Customer invitation context may have at most one Pending invitation; the exact physical key is pending CA-03/CA-04 identity-binding reconciliation.
- A stale Pending invitation must be transitioned to Expired before a replacement is created.
- An Active relationship blocks new invitation creation when the exact mapping identifies the target and blocks acceptance after Auth-linked profile resolution; stale competing Pending invitations are invalidated. An Athlete block follows PD-UX-08.
- A Pending invitation must not require an AthleteProfile ID before acceptance. The current SQL draft violates this invariant and is blocked.
- **Approved Project Owner decision (2026-12-18):** Pending invitations with the same normalized recipient email are competing invitations. A successful acceptance atomically invalidates all other Pending invitations in that normalized-email group. Email is only a pre-acceptance invitation-correlation key, never a permanent Athlete identity or profile lookup key; no plus-tag, dot or other alias folding is allowed.
- The invitation recipient is immutable after issue. If the Auth user's verified email changes before acceptance, the old invitation no longer matches and must be revoked/reissued to the new address. After acceptance, Auth user ID/profile linkage is authoritative and later email changes do not change the mapping.
- Pending invitations sent to different normalized email addresses are not correlated as competitors before acceptance. The Active-relationship uniqueness rule must still prevent a second relationship if a different-address invitation is later accepted.
- A revoked relationship does not revive an old invitation.
- Token material must never be returned in general list/read queries or written to logs; only a cryptographic token hash is persisted.

### 4.1 Approved competing-invitation correlation

The normalized recipient email is the coordination key for Pending invitations before AthleteProfile resolution:
- Invitation creation persists both the delivery recipient and its immutable normalized comparison value.
- All Pending invitations sharing the same normalized value belong to one competing-invitation group, including invitations issued by different Coaches.
- Acceptance is allowed only when the authenticated user's current email is verified and normalizes to the stored invitation value.
- The successful acceptance transaction invalidates every other Pending invitation in that group. The winning invitation is Accepted; the others become Invalidated.
- This grouping does not prove that two different email addresses belong to the same person. Different-address invitations remain separate until presented by an authenticated user; the one-Active-Coach-per-Athlete invariant remains the final identity-based backstop.
- Email normalization must not be used to find, expose, claim or merge an unlinked AthleteProfile.

The transaction design must serialize operations on the normalized-email coordination key and the accepting Auth-user/profile key before mutating invitation, profile, mapping and relationship rows. Under approved PD-UX-05, no mapping row exists while an invitation is Pending; the acceptance transaction creates/binds the mapping only after Customer ownership/state and verified identity checks. The concrete lock primitive, lock ordering across Customer/mapping rows and behavior when an Active relationship already exists remain CA-03/CA-04 design work. Do not infer that the existing profile-first lock order can be retained unchanged.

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
| Create invitation | Stable coordination key and lock order are unresolved until pending-invitation identity binding is designed; do not assume an AthleteProfile row exists | Invitation + audit + email outbox intent |
| Accept invitation | Resolve/create profile under the unique Auth-user coordination rule; lock invitation/mapping/relationship rows in a documented deterministic order | Accept invitation, bind/create mapping, create relationship, invalidate competing Pending invitations, audit/outbox intent; exact atomic sequence is blocked pending CA-03/CA-04 |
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
| DB-01–DB-26 | Schema, domain coverage, lifecycle, authorization and operational issues above | Technical design | Resolve in P2; no product behavior inferred |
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


## 13. Full MVP domain coverage audit (R-76–R-233)

The initial DDL draft is not a complete MVP schema. The approved product baseline extends beyond invitations, publications and workout execution. The following domains must be designed before P2 can close.

### DB-13 — Athlete profile persistence (R-76–R-78, R-91–R-92)
The current `athlete_profiles` table is only an identity shell (ID, nullable Auth user and timestamps). It does not define the athlete-managed profile attributes, profile editing, verification-sensitive email behavior, or profile visibility contract. Define profile fields and sensitivity classification from the approved product requirements. Do not copy Coach Customer fields into the global profile or propagate profile edits into Customer records or snapshots.

### DB-14 — Goals and proposals (R-128–R-132)
No goal or goal-proposal relations exist in the SQL draft. Design relationship-scoped goals with statuses Active/Achieved/Cancelled/OnHold, explicit transitions, immutable achieved state, and athlete proposals accepted/rejected by Coach. Preserve proposal history. Access ends for former Coach after revocation; do not make goals global Athlete data by default.

### DB-15 — Measurements, corrections and voiding (R-133–R-140)
No measurement aggregate exists. Design measurement events with type, value, explicit unit, measured_at, recorded_at, author, notes and provenance. Corrections must be append-only with old/new value, author, timestamp and optional reason. Logical voiding must be supported; statistics use effective corrected values and exclude voided measurements. Coach writes require Active relationship; Athlete access follows own-data rules. Do not infer units or values.

### DB-16 — Export and deletion workflows (R-79–R-82, R-173, R-199)
No export-job or deletion-request state machine exists. Design asynchronous export with scoped contents (Athlete-owned profile, publications, executions, revisions, measurements and relationship history; never Coach-private Customer data or other athletes' data). Design deletion request states Requested/UnderReview/Completed/Rejected, category-level disposition, legal hold, cache/media/storage/backup propagation and restore reapplication. D-05 controls retention periods and lawful basis; no period may be invented.

### DB-17 — Statistics and derived data (R-83–R-90)
Statistics are approved MVP descriptive views, but the schema/design currently specifies only execution facts and a few aggregation notes. Define canonical source events, effective values after revisions/voids, units, query windows and authorization. Any cache/materialization must be rebuildable and invalidatable. Statistics must not block execution writes. Exclude clinical inference, e1RM, normalization and cross-athlete ranking.

### DB-18 — Calendar and personal schedule (R-118–R-127)
The current schema covers publication validity dates but not planned session dates, Athlete personal schedule or original planned-date snapshot. Specify which schedule fields are captured in publication snapshot and whether personal schedule requires a separate private relation. A planned date never creates an execution or auto-skips a session. Date-only values remain distinct from UTC timestamps.

### DB-19 — Notification routing completeness (R-70–R-75)
The current notification model is generic but lacks a complete event/recipient catalogue and explicit behavior for execution completion/correction, relationship revocation and publication withdrawal. Use the approved event routing in R-71. No post-revocation notification to an ex-Coach. Notification event creation is atomic with business state; delivery is asynchronous. A stale notification never grants access.

### DB-20 — Migration, feature flags and compatibility (R-60–R-65, R-116, R-170)
Design the feature-flag source and server enforcement, additive migration strategy, idempotent backfill/reporting, interruption/retry behavior, rollback/forward-repair and compatibility with legacy identifiers. The initial DDL is not a migration plan and does not specify these operational controls.

### DB-21 — Schema state and timestamp integrity
The draft has status checks but does not fully constrain lifecycle timestamp combinations. Review invitation Accepted/Rejected timestamps, mutually exclusive terminal timestamps, execution Completed/Abandoned timestamp exclusivity, relationship revoked actor/time consistency, and audit/event immutability. Use database constraints where possible and transition RPCs/triggers for cross-row invariants.

### DB-22 — Idempotency replay authorization
The draft stores a response payload under actor/operation/key. Specify retention and replay behavior. A replay must not disclose resource data after relationship revocation or permission change. Either persist a non-sensitive operation receipt and re-authorize resource reads, or revalidate current authorization before returning any resource-bearing response. Reusing the same key with a different request hash must conflict.

### DB-23 — Invitation email normalization and identity
**Product rule approved:** use case-insensitive `lower(trim(email))` comparison for invitation correlation and verified-email acceptance; do not apply provider-specific alias folding (dots/plus tags), and do not use email as permanent/global Athlete identity. The issued invitation recipient and normalized comparison value are immutable. An Auth email change before acceptance requires revoke/reissue; after acceptance the Auth user ID/profile link remains authoritative. **Validation still required:** confirm exact Supabase Auth normalization behavior on the pinned runtime and prove the same-email Pending-set invalidation under independent concurrent sessions.

### DB-24 — Media asset contract
The approved direction requires immutable private object revisions. Define asset owner, upload authorization, object key generation, media type/size constraints, checksum/metadata, source-to-publication binding, retention/deletion linkage, and signed URL authorization. Existing `user-backups` must not be reused. No permanent public URL.

### DB-25 — Access after relationship revocation
Complete the resource matrix for all new domains, including goals, proposals, measurements, statistics, notifications, exports and media. R-77/R-79/R-87/R-139 require revocation to remove Coach access to Athlete personal data and derived aggregates while preserving Athlete history. Technical audit metadata remains separately classified.

### DB-26 — Outbox delivery contract
Define bounded retries, terminal failure, dead-letter visibility, manual redrive authorization, lease renewal, maximum processing duration and delivery status projection for Coach/Athlete UI. At-least-once delivery must be idempotent. Email failure must not roll back invitation creation; in-app event creation must remain atomic with business operation.

## 14. P2 domain coverage matrix

| Product domain | Requirement range | Present in current DDL | P2 design action |
|---|---|---|---|
| Identity and explicit Customer mapping | R-01–R-30, R-76–R-78 | Partial | Complete profile attributes, lifecycle and mapping cardinality |
| Invitation/relationship/block | R-01–R-59 | Core tables present | Resolve state/timestamp and uniqueness issues |
| Publication/snapshot/media | R-107–R-127, R-183, R-213 | Partial | Complete snapshot, schedule and media asset contracts |
| Execution/revisions | R-30–R-59, R-83–R-90 | Core tables present | Complete constraints, corrections, statistics source |
| Goals/proposals | R-128–R-132 | Missing | Add aggregate design |
| Measurements/revisions | R-133–R-140 | Missing | Add aggregate design |
| Notifications/outbox | R-70–R-75 | Partial | Complete event routing and retry semantics |
| Statistics | R-83–R-90 | Derived only | Define deterministic queries/materialization contract |
| Export/deletion | R-79–R-82, R-173, R-199 | Missing | Add asynchronous workflows and deletion graph |
| Calendar/personal schedule | R-118–R-127 | Partial | Define publication and personal schedule data |
| Feature flags/migration | R-60–R-65, R-170 | Missing | Define compatibility and progressive activation |

P2 cannot close until these approved MVP domains are covered. This is a scope completeness correction, not an expansion: the product baseline already includes them.

## 15. Field-level data dictionary

`docs/coach-athlete-p2-data-dictionary.md` records the current SQL field inventory, ownership and sensitivity classification, missing approved MVP aggregate contracts, cross-domain invariants and an explicit Open disposition for DB-01–DB-26. It is a design proposal, not an approved physical schema. Reconcile this dictionary with the RPC/query catalogue and UX field contracts before P2 closure.

## 16. Updated P2 exit checklist

- [ ] Resolve or disposition DB-01–DB-26.
- [ ] Complete profile, goals, measurements, export/deletion, calendar and statistics domain designs, using the field-level data dictionary as the review baseline.
- [ ] Complete event routing, outbox retry and notification access design.
- [ ] Complete feature flag and legacy migration/recovery design.
- [ ] Complete resource-level authorization matrix for all MVP domains, including field-level visibility and sensitivity.
- [ ] Trace every R-01–R-233 to schema/design/test or explicitly mark out-of-scope/deferred.
- [ ] Keep D-05/D-07/D-09/D-10 external gates open until evidence exists.


## 17. DB-01–DB-12 evidence-based disposition review

This review separates a recommended design direction from closure. **None of DB-01–DB-12 is marked Resolved** because the current DDL/RPC files are review drafts and have not been validated against PostgreSQL/Supabase. The recommendations below preserve approved product behavior; they are not executable SQL instructions.

| Issue | Draft evidence | Recommended design disposition | Required design change / proof | Current status |
|---|---|---|---|---|
| DB-01 Mapping lifecycle and uniqueness | `coach_customer_athlete_mappings` has permanent `UNIQUE(coach_user_id, customer_id)` plus nullable `archived_at`; no active-only lifecycle index | Preserve one mapping row as the stable historical identity; archiving changes operational visibility, and reactivation should reuse that row rather than create a duplicate generation | Specify archive/reactivation transition, actor/time audit and whether archived mapping may be reactivated only after checking no conflicting active mapping. Test archive → reactivate and concurrent reactivation | **Design change required** |
| DB-02 One active mapping per Coach/Athlete | Existing unique key is Coach + Customer, not Coach + AthleteProfile; multiple Customer rows owned by same Coach could map to one AthleteProfile | Enforce at most one non-archived mapping for `(coach_user_id, athlete_profile_id)`; retain historical archived rows | Add a named partial unique invariant or equivalent serialized RPC/constraint design; test two Customer IDs mapping to same Athlete concurrently and after archive | **Design change required** |
| DB-03 Relationship/profile identity lifecycle | `athlete_profiles.user_id` is nullable, unique, and `ON DELETE SET NULL`; profile data is retained when Auth user is deleted | Treat Auth linkage as an optional, explicitly managed link, not global identity. Auth deletion must not trigger email-based relinking. Any future relink requires an authenticated, verified, explicit process and retention disposition | Define states for unlinked/linked profile and account deletion/recreation; define what happens to Active relationships on Auth deletion; align deletion and legal holds with D-05; test duplicate link and account recreation | **Open — external policy dependency** |
| DB-04 Composite FK and redundant uniqueness | `athlete_profiles` declares `UNIQUE(id, user_id)`; current mapping FK references only profile `id`; no downstream composite FK shown that consumes `(id,user_id)` | Remove redundant composite uniqueness unless a documented FK requires it. Keep `user_id UNIQUE` for one profile per linked Auth account | Produce FK dependency inventory from the complete proposed schema; verify nullable composite-key semantics against supported PostgreSQL version | **Design change required** |
| DB-05 Frozen execution uniqueness | Partial unique index is filtered by `status='in_progress' AND frozen_at IS NULL`, so a second InProgress row with the same athlete/publication/session key is structurally possible while the first is frozen | A frozen execution remains the InProgress execution for that exact publication/session identity. A new relationship generation receives a new publication identity, so it does not need to reuse the old key | Recommended invariant: unique `(athlete_profile_id, publication_id, session_key)` for all `status='in_progress'`, including frozen rows. Confirm no approved flow requires a second InProgress on the same publication/session after freeze; add regression tests | **Design change required** |
| DB-06 Publication immutability | DDL checks valid status/timestamp combinations but permits ordinary UPDATE absent grants/triggers; RPC draft describes immutable snapshot fields and status transitions | Make publication prescription, owner, recipient, source identity, version, snapshot, media references and validity window immutable after insert. Permit only Published→Superseded or Published→Withdrawn through narrow RPCs | Define immutable-column trigger contract and allowed transition matrix, including `superseded_by_publication_id`; test direct mutation and concurrent republish | **Design change required** |
| DB-07 Execution child invariants | Set rows enforce positive reps and load/RPE format; no declarative rule prevents Pending/Skipped exercise having sets; child writes rely on RPC | Keep all child mutations behind parent-locking RPCs. Validate Pending/Skipped have no performed sets; Completed may have zero or more; verify every child belongs to the authorized execution and state | Add explicit RPC validation/trigger defense and cross-execution ownership tests. Preserve partial completion and performed-set-only semantics | **Open — RPC contract refinement** |
| DB-08 Revision target integrity | Revision has polymorphic `target_type/target_id` without target FK; field_path is only non-empty | Retain polymorphic target only if RPC validates target belongs to same execution and field path is allowlisted by target type. Revisions and audit remain append-only | Define exact field-path allowlist, null/delete semantics for old/new values, sequence allocation/locking and revision projection; test foreign target, unsupported path and direct update/delete | **Open — RPC contract refinement** |
| DB-09 Outbox terminal/retry semantics | Outbox has Pending/Processing/Sent/Failed, `attempt_count`, `next_attempt_at`, error code and lease fields; no max-attempt/dead-letter/manual redrive policy | Define bounded retry with configurable policy; after exhaustion move to a terminal dead-letter disposition that remains observable. Redrive must be explicit, authorized, audited and idempotent. Do not select numeric attempts/backoff without operational evidence | Define state machine, retryable/permanent error classification, lease renewal/expiry, maximum processing duration, terminal timestamp and redrive semantics; D-09 provider-specific behavior remains external | **Open — operational contract** |
| DB-10 Privacy classification and deletion graph | DDL includes direct identifiers, snapshots, execution facts, audit metadata and media references; no deletion workflow tables; D-05 external | Classify data by owner, sensitivity, exportability, deletion/anonymization action, legal-hold dependency, backup propagation and post-restore reapplication. Do not set retention periods | Complete category matrix and deletion dependency graph; obtain D-05 legal/privacy approval before final retention policy or destructive operations | **Open — D-05 external gate** |
| DB-11 In-app notification scope | `user_notifications` is generic; R-71 defines event routing; P3 now has routing table | Use R-71 as the authoritative recipient matrix. Persist minimal event metadata; opening a notification rechecks current authorization. No sensitive execution details in notification/email payloads | Reconcile every R-71 event to event type, recipient resolution, payload allowlist, dedup key and behavior after revocation/withdrawal; test missing-account recipient and stale notification | **Open — cross-document reconciliation** |
| DB-12 Media source and attachment contract | `workout_publication_media` records publication/media key/object version/type/metadata; repository inspection found no custom-exercise media field/path; existing `user-backups` is a backup bucket | Keep publication media as a separate private immutable asset capability. Do not reuse backup bucket or invent a source media URL. Publication references exact immutable revision and receives short-lived signed URL only after authorization | Define asset source/owner, upload authorization, allowed type/size, checksum/metadata, object-key generation, source selection/upload UX, publication binding, deletion/restore and signed URL authorization. Numeric limits remain open until product/ops evidence | **Open — contract incomplete** |

### 17.1 Cross-cutting database invariants to carry into the physical design

1. **Mapping uniqueness:** one active mapping per Coach/Athlete, while preserving archived mapping history.
2. **Execution uniqueness:** one InProgress execution per exact Athlete/publication/session identity, whether editable or frozen.
3. **Snapshot immutability:** no UPDATE/DELETE of published prescription/media identity; only explicitly permitted lifecycle transition fields can change.
4. **Child ownership:** every exercise/set/revision target must resolve to the same parent execution; clients cannot write child rows directly.
5. **State timestamps:** every terminal status has exactly its corresponding timestamp/actor; incompatible timestamps are null. Invitation Accepted/Rejected currently share `responded_at`, so the design must additionally preserve which terminal transition occurred and reject contradictory metadata.
6. **Outbox lease fencing:** only the current lease token may acknowledge, retry, or dead-letter a claimed row; expired workers cannot overwrite a newer claim.
7. **Authorization-safe replay:** idempotency replay must not disclose a resource after relationship revocation or other authorization change.
8. **Deletion resilience:** deletion/anonymization decisions must survive cache rebuild, media restore and database restore, subject to D-05-approved policy.

### 17.2 P2 disposition summary

- **Design change required:** DB-01, DB-02, DB-04, DB-05, DB-06.
- **RPC contract refinement required:** DB-07, DB-08.
- **Operational / external / cross-document closure required:** DB-03, DB-09, DB-10, DB-11, DB-12.
- **Resolved:** none.
- **Runtime validation:** not performed; no PostgreSQL/Supabase parser, migration replay, RLS or concurrency evidence is claimed.


## 18. DB-13–DB-26 evidence-based disposition review

The data dictionary and P3 aggregate catalogue provide a field/operation starting point. The following review identifies the remaining design decisions and evidence needed. **No item is marked Resolved.** Where a recommendation is stated, it is a design direction to reconcile with the approved requirements, not a physical schema approval.

| Issue | Existing design evidence | Recommended disposition | Closure evidence | Status |
|---|---|---|---|---|
| DB-13 Athlete profile persistence | AthleteProfile is an identity shell in DDL; dictionary distinguishes profile attributes from Auth identity, Customer and preferences | Keep Auth email/account linkage outside editable profile fields. Define only explicitly approved AthleteProfile attributes; field-level owner, validation, sensitivity, Coach projection during Active relationship, export/deletion behavior | Approved field catalogue with data type, nullable/unknown semantics, edit authority, projection and retention classification; profile CRUD/query contract and tests | **Open — field catalogue required** |
| DB-14 Goals and proposals | P2 dictionary/P3 contract define relationship-scoped goals, four statuses and separate proposal history; no physical schema | Keep agreed Goal and Athlete Proposal as separate aggregates/records. Achieved is immutable; OnHold reactivation explicit; proposal acceptance applies a validated change atomically | State transition truth table, field mutability matrix, proposal representation, concurrency/idempotency and RLS matrix | **Open — lifecycle/schema design required** |
| DB-15 Measurements/revisions/voiding | Dictionary defines type/value/unit/measured_at/recorded_at/author/provenance; P3 requires append-only correction and logical void | Use canonical measurement event plus append-only correction history and explicit void disposition. Do not reuse execution revision table without proving common invariants | Type/unit compatibility catalogue, precision/value model, provenance enum, correction sequence, void audit, effective-value query and statistics linkage | **Open — value/unit contract required** |
| DB-16 Export/deletion | P2/P3 describe async export and deletion states; D-05 remains external; no DDL aggregate exists | Separate ExportJob from DeletionRequest and from category-level deletion disposition/restore ledger. Export artifacts private, expiring and reauthorized on download | State machines, scope schema, worker lease/retry, artifact expiry/access, category disposition and restore reapplication; legal approval remains D-05 | **Open — workflow/schema and D-05 gate** |
| DB-17 Statistics/derived data | P3 identifies read-only derived queries; execution/revisions/measurements are canonical sources | Prefer query-derived MVP statistics until measured load proves materialization necessary. Any cache must be rebuildable, versioned and invalidatable; never a source of truth | Metric-by-metric formula catalogue, timestamp, unit, grouping, inclusion/exclusion, missing/zero/void semantics, authorization and deterministic rebuild tests | **Open — metric catalogue required** |
| DB-18 Calendar/personal schedule | Dictionary distinguishes publication schedule snapshot and private Athlete personal schedule; no calendar tables | Keep Coach schedule inside immutable publication snapshot. Keep Athlete personal schedule as a separate Athlete-owned aggregate only for supported personal entries; it cannot mutate publication or create execution | Session occurrence key, date-only/zoned field semantics, timezone/DST examples, ownership/RLS, reschedule and no-auto-execution tests | **Open — schedule contract required** |
| DB-19 Notification routing | P3 R-71 table enumerates events/recipients/channels; SQL inbox/outbox is generic | Make R-71 the single event routing source. Business event and delivery intents are atomically persisted; inbox insertion/delivery retries deduplicate by stable event and recipient | Event-to-recipient/channel/payload matrix, account-association rules, revocation behavior, dedup keys and atomicity tests | **Open — P2/P3 reconciliation required** |
| DB-20 Feature activation/migration | R-60–R-65 and R-170; P3 calls for server-side environment-aware flags; SQL has no activation table | First inspect existing application/remote flag mechanisms. If none meets server-side authorization requirements, specify a minimal environment-aware server-side assignment contract. Disabled means backend denial, not UI hiding | Inventory of existing sources, ownership and environment isolation, default-deny evaluation, operator permissions, migration batch state/retry/rollback and direct API tests | **Open — repository/remote inventory required** |
| DB-21 State/timestamp integrity | SQL checks cover some status combinations but invitation Accepted/Rejected share `responded_at`; no full truth tables | Define one truth table per state machine. Each terminal state has required and mutually exclusive timestamp/actor fields; server transitions only. Avoid adding redundant timestamp columns if one typed transition record is sufficient | Invitation/relationship/publication/execution/outbox truth tables; CHECK/unique/trigger/RPC allocation; direct mutation and contradictory timestamp tests | **Open — lifecycle integrity design required** |
| DB-22 Idempotency replay authorization | P3 defines key scope/hash and current authorization recheck; DDL stores arbitrary response_payload | Persist a minimal operation receipt where possible. If response contains resource data, reauthorize the resource and project current permitted fields on replay; same key/different hash conflicts | Response classification, retention policy, in-flight duplicate behavior, revoked-resource replay tests and payload minimization | **Open — replay contract required** |
| DB-23 Invitation email normalization | DDL uses generated `lower(btrim(email))`; P2 warns against alias folding; acceptance checks verified Auth email | Normalize only whitespace and case consistently with Auth provider semantics. Do not strip plus tags/dots or use email as identity. Recipient is immutable once token issued | Explicit canonicalization function/spec shared by create/inbox/accept; tests for case/whitespace, Unicode/domain handling and plus/dot preservation; confirm Supabase Auth behavior | **Open — canonicalization evidence required** |
| DB-24 Media asset contract | DDL stores media key/object version/type/metadata; D-04 direction is immutable private revisions; existing backup bucket is not suitable | Define a dedicated private media namespace/bucket contract, immutable object keys and metadata allowlist; signed URL only after resource authorization. No permanent public URL | Upload/finalize/resolve lifecycle, source ownership, MIME/size limits, checksum, revision binding, Storage policies, expiry and deletion/restore tests | **Open — media contract required** |
| DB-25 Post-revocation access | P2 access matrix covers core resources; DB-25 calls for goals, measurements, statistics, exports, notifications, media and cache | Revoke Coach access to all Athlete-owned/relationship-scoped personal data and derived aggregates at operation time. Preserve Coach-owned source records and Athlete's own history. Treat export and signed URL as protected channels | Resource × actor × lifecycle matrix for tables, RPCs, query projections, notifications, exports, media URLs and caches; direct-ID and stale-cache tests | **Open — complete authorization matrix required** |
| DB-26 Outbox delivery | DDL has lease token/expiry and retry state; P3 defines at-least-once delivery; terminal/dead-letter details remain open | Use lease-token fencing, bounded configurable retries and explicit terminal/dead-letter state; authorized audited redrive only. Keep external provider calls outside DB transactions | State transition diagram, retryable/permanent error taxonomy, lease renewal/reclaim, attempt cap policy, redrive, delivery projection and crash/replay tests | **Open — operational contract required** |

### 18.1 Cross-domain closure dependencies

- DB-13 and DB-23 depend on verified Auth-provider semantics and must not introduce a parallel identity source.
- DB-14/15/17 must agree on canonical values, revision semantics and derived statistics.
- DB-16/24/25 must share a privacy classification and deletion/restore graph; D-05 remains an external approval.
- DB-18 must align publication snapshot identity with the workout codec/session key contract from P1/P3.
- DB-19/22/26 must use the same event identity, idempotency, authorization and retry model.
- DB-20 rollout controls must be environment-aware and server-enforced; feature activation never grants resource access.

### 18.2 Combined DB-01–DB-26 disposition

| Disposition | Issues |
|---|---|
| Design change required | DB-01, DB-02, DB-04, DB-05, DB-06 |
| RPC / integrity contract refinement | DB-07, DB-08, DB-21, DB-22 |
| Field/domain contract incomplete | DB-13, DB-14, DB-15, DB-17, DB-18, DB-23, DB-24, DB-25 |
| External / operational / cross-document evidence required | DB-03, DB-09, DB-10, DB-11, DB-12, DB-16, DB-19, DB-20, DB-26 |
| Resolved | **None** |

All DB issues remain open until the stated artifact and review evidence exist. Static document consistency is not PostgreSQL validity, Supabase parity, RLS verification or concurrency proof.

## 19. Core lifecycle truth tables and authorization closure proposal

This section consolidates core relational domains against R-01–R-59, R-66–R-75, R-107–R-117 and R-163–R-178. It is a design baseline, not approved physical DDL.

### 19.1 Canonical lifecycle truth tables

| Aggregate | Allowed transitions | Terminal / immutable behavior | Required server invariants |
|---|---|---|---|
| Customer↔Athlete mapping | Unmapped → Active; Active → Archived; Archived → Active only by explicit Coach action after uniqueness checks | Stable mapping identity/history; archive is not relationship revocation | Owner Customer check; one non-archived mapping per Coach/Athlete; archive/reactivation serialized |
| Invitation | Pending → Accepted / Rejected / Revoked / Expired / Invalidated | Every terminal state non-actionable; no token reuse | Server clock; seven-day expiry; verified recipient email; one Pending per Coach/mapping; competing pending invalidated on acceptance |
| Relationship | Created Active → Revoked | Revoked terminal; new relationship requires new invitation and identity | One Active Coach per Athlete; no self-relation; actor/time; freeze all InProgress executions atomically |
| Athlete block | Absent → Active block → Removed | Prevents new relationship; check at invitation creation only for an exact mapped target, otherwise at verified acceptance after Auth-linked profile resolution; does not revoke existing relationship | Athlete-only mutation/read; blocked Coach cannot enumerate |
| Publication | Published → Superseded or Withdrawn | Snapshot/version/recipient/source/media/schedule/validity immutable | One current Published version per relationship/source plan; version serialized; only lifecycle RPC changes status |
| Execution | InProgress → Completed or Abandoned; InProgress → frozen marker on revocation | Completed immutable; Abandoned terminal; frozen InProgress read-only and not resumable while relationship revoked | One InProgress per Athlete/publication/session including frozen; explicit start; parent-locking child mutations; completion requires all exercises Completed/Skipped |
| Execution revision | Append revision to Completed execution | Append-only; never updates base execution or earlier revision | Target belongs to same execution; target/path allowlist; serialized sequence; author from auth context |
| Goal | Active ↔ OnHold where explicit; Active → Achieved or Cancelled; OnHold → Active only explicit | Achieved immutable; Cancelled reactivation not approved | Relationship-scoped; Coach mutation only while Active; versioned transitions and audit |
| Goal proposal | Submitted → Accepted or Rejected | Decision terminal; proposal retained | Athlete submits; Coach decides only while Active; acceptance applies validated change atomically; one decision winner |
| Measurement | Recorded → corrected by append-only revisions; Recorded → Voided | Original retained; void excludes effective value/statistics | Explicit type/value/unit/provenance; measured_at distinct from recorded_at; author; no inferred units |
| Notification | Unread → Read | Business event unaffected; history may remain after access changes | Recipient-only; dedup by stable event/recipient; opening target reauthorizes |
| Export job | Requested → Processing → Completed / Failed; cancellation only if separately approved | Artifact private and expiring; source records unchanged | Subject-scoped package; download reauthorizes; excludes Customer/other-Athlete data |
| Deletion request | Requested → UnderReview → Completed / Rejected | Terminal decision audited; no indiscriminate immediate delete | Category disposition, dependency graph, media/cache/export/backup treatment; restore reapplication; D-05 governs legal decisions |
| Outbox delivery | Pending → Processing → Sent / retry Pending / terminal Failed or DeadLetter | Only current lease holder may transition; redrive explicit | Bounded retry; lease fencing/expiry; stable event dedup; external calls outside DB transaction |

Lifecycle clarifications:
- Invitation Accepted and Rejected must remain distinguishable even if a shared responded_at timestamp is retained. Status is authoritative; terminal metadata must be mutually consistent.
- Expiry is server-authoritative whether applied by worker or lazily. A stale Pending row is never actionable after expires_at.
- Withdrawn and Superseded are distinct. Withdrawal is explicit; supersession follows a newer publication. Both block new starts; existing InProgress continuation follows D-01 and relationship state.
- Revocation wins over execution continuation only when its transaction commits first. If save/complete commits first, the completed state remains; if revocation commits first, later writes fail and InProgress is frozen.
- Goal Cancelled reactivation is not approved. Do not treat it as symmetric with OnHold.
- Export cancellation is not approved merely because the job is asynchronous.

### 19.2 Resource × actor × lifecycle authorization baseline

| Resource | Athlete | Active Coach | Revoked Coach | Other / anonymous |
|---|---|---|---|---|
| AthleteProfile | Own read/update allowlist | Minimal relationship-authorized projection | No personal projection | Denied; no enumeration |
| CoachProfile | No default access | Own read/update only | Own CoachProfile remains Coach-owned | Denied |
| Customer / mapping | No access | Own Customer/mapping only | Own Customer remains Coach-owned; mapping history administrative only | Denied |
| Invitation | Verified-recipient inbox; no token hash | Own invitation read/revoke/resend same pending invitation | Own historical invitation metadata only | Denied |
| Relationship | Own history; revoke/block | Own history; revoke/archive | Own administrative status only | Denied |
| Publication | Own assigned snapshot/history | Own authored snapshot/history | Own Coach-authored publication may remain Coach-owned; no Athlete execution projection | Denied |
| Execution/revisions | Own read; mutate own InProgress; append corrections to own Completed | Read only while relationship Active | Denied, including direct IDs/history | Denied |
| Goals/proposals | Own goals read; submit proposal; own proposal history | Read/write relationship goals; decide proposals while Active | Denied | Denied |
| Measurements/statistics | Own read/write only supported personal subset; own stats | Read/write only while Active and authorized | Denied, including derived aggregates | Denied |
| Coach publication calendar | Own publication data as assigned Athlete | Own publications | Own publication metadata as Coach-owned | Denied |
| Athlete personal schedule | Own private operations only as R-123 specifies | No access | No access | Denied |
| Notifications | Own recipient inbox | Own recipient inbox | Own historical row may remain; target access rechecked | Denied |
| Media | Exact publication revision after current authorization | Exact owned/assigned revision while authorized | No new URL for revoked relationship-bound asset | Denied |
| Export/deletion | Own request/status/download; own deletion request | No Athlete export; reviewer only if separately authorized | No ex-Athlete export | Denied |
| Audit/idempotency/outbox | No direct table access | No direct table access | No direct table access | Denied; restricted server roles only |

All access is checked at operation time. Cache, notification, route, identifier, previous signed URL, idempotency receipt or relationship history is never an authorization grant. Previously issued signed URLs cannot be assumed instantly revocable; short TTL bounds exposure, while new issuance is denied after revocation.

### 19.3 Constraint and transaction design dispositions

| Concern | Recommended design disposition | Implementation proof required |
|---|---|---|
| Mapping archive/reactivation | Reuse stable mapping identity; serialize reactivation; enforce one active mapping per Coach/Athlete | Partial uniqueness/transaction tests for duplicate Customer mappings and concurrent reactivation |
| Frozen execution uniqueness | Unique InProgress key includes frozen rows | Concurrent start after freeze; no duplicate row |
| Publication immutability | Allowlist lifecycle fields; no ordinary authenticated DML | Direct update/delete denial and republish race tests |
| Execution children | Parent-locking transaction; Pending/Skipped cannot have performed sets | Cross-parent ID, concurrent completion and revoke-vs-save tests |
| Revision targets | Typed same-execution target validation; strict target/path allowlist; explicit old/new representation including nullable values | Cross-execution target, unsupported path, null transition and concurrent sequence tests |
| Outbox | Lease fencing token, bounded retries, terminal dead-letter and audited redrive | Expired worker cannot acknowledge; duplicate provider delivery deduped |
| Idempotency | Key scoped to authenticated actor + operation; canonical request hash; resource-bearing replay reauthorizes | Same-key retry, changed-payload conflict, post-revocation replay |
| RLS / SECURITY DEFINER | No arbitrary-user authorization helpers; fixed search_path, least privilege, explicit EXECUTE grants, service role server-only | Independent-account RLS tests and privilege inspection |

### 19.4 P2 disposition status rule

DB-01–DB-26 have conceptual dispositions sufficient to carry into physical design review, but none is runtime-verified or Resolved. Remaining evidence is split between design artifacts required before implementation and implementation-stage proof: PostgreSQL-valid constraints, RLS/grants, migration replay, concurrency and Storage policy tests. P2 cannot close until every issue has named schema/RPC/policy counterparts and external gates are explicitly accepted as implementation/release dependencies.

## 20. Final design recommendations for DB-08 and DB-20

### DB-08 — Completed execution correction field-path allowlist (recommended)

The product baseline permits the Athlete to correct their own recorded execution data through append-only revisions. The recommended allowlist is intentionally narrow:

| Target type | Allowed field paths | Notes |
|---|---|---|
| Execution exercise | status, notes | Status correction limited to valid Completed/Skipped values; no change to publication prescription identity |
| Performed set | reps, load_value, load_unit, rpe, notes, voided | Reps positive integer; load nullable with explicit kg/lb; RPE nullable 0–10 in 0.5 increments; voided is a logical exclusion from current statistics, never physical deletion |

Forbidden paths include execution ID/owner/publication/session key, timestamps, relationship identity, exercise/set identity/order, source snapshot fields, actor/author, revision metadata and any arbitrary JSON path. Old/new values must preserve explicit null and void semantics. A revision must target a child row belonging to the same Completed execution. This is a recommended design allowlist; it must be confirmed against the final execution domain model and covered by EXE-026/027 before physical schema approval.

### DB-20 — Server-side feature assignment source

Repository inspection found billing entitlement infrastructure, but no general-purpose Coach–Athlete feature-flag service. Billing entitlements must not be reused as feature authorization or made a prerequisite for the MVP.

Recommended conceptual source: a dedicated environment-scoped feature assignment configuration with:
- feature key and environment;
- optional account targeting or rollout cohort;
- enabled/disabled value with default-deny when no assignment exists;
- operator actor and update timestamp;
- audit history and safe rollback to disabled;
- server-side evaluation shared by RPC/Edge Function boundaries;
- independent resource authorization after flag evaluation.

The Flutter client may consume the evaluated capability for presentation but cannot override it. The assignment source must not contain billing state or grant access to data. Exact operator role, configuration storage and environment provisioning are implementation design; no current billing table is approved for this purpose.



## 20. Adopted product decisions affecting database/security design (2026-12-17)

The following decisions supersede any earlier open-gate wording in this design draft:

### 20.1 AthleteProfile creation and linking (PD-UX-01)
- The invitation is the only MVP onboarding entry point; no global AthleteProfile directory or candidate search is exposed.
- On verified invitation acceptance, resolve the AthleteProfile already linked to the authenticated `auth.uid()`. If one exists, reuse it.
- If none exists, create exactly one AthleteProfile and link it to the authenticated user in the same transaction that consumes the invitation and activates the relationship.
- Do not claim or link an unlinked historical AthleteProfile based on email, name, phone or other profile attributes. Do not auto-merge duplicates.
- Unlinked historical profiles remain inaccessible through normal user discovery and require a separately authorized, audited manual-resolution process. This process is outside MVP.
- Enforce one AthleteProfile per Auth user with a database uniqueness invariant; acceptance must be idempotent and concurrency-safe.

### 20.2 Invitation identity projection (PD-UX-02)
- Invitation list/detail/email projection may include only an explicitly configured Coach display name.
- If no display name is configured, use generic Coach wording; do not fall back to Auth email or legal identity.
- Phone, bio, avatar, website, subscription and Customer fields are excluded from invitation payloads and logs.
- This is a data-minimization product contract; D-05 privacy/legal review remains required before production release.

### 20.3 Publication media deferred from MVP (PD-UX-03)
- No media tables, upload commands, Storage buckets/policies, signed URL resolver or media UI are required for MVP solely to support Coach–Athlete publications.
- Existing Storage usage for user backups is unaffected.
- Preserve future design notes for private immutable object revisions, exact publication-snapshot references and short-lived signed URLs. Do not build these as part of MVP.
- Remove media-specific acceptance from MVP readiness; media re-enters scope only through an approved change request with type/size/capacity/security constraints.

### 20.4 Traceability baseline
BASE-001–BASE-106 are the adopted canonical early requirement inventory for the former R-01–R-59 narrative scope. No BASE-to-legacy-R alias is asserted. D-01–D-03 must be traced by decision and canonical statement, not guessed legacy ID.

### 20.5 Scope and verification boundary
These are product/design dispositions. They do not prove deployed schema parity, RLS correctness or PostgreSQL constraint behavior. Validate uniqueness, FK semantics, transactional acceptance, RLS and concurrency in the disposable runtime before migration deployment. No SQL has been executed by this decision record.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.

## 21. Final P2 planning disposition and evidence boundary (2026-12-18)

The current consolidated disposition is in the P2 data dictionary §12 and supersedes earlier blanket Open wording where a later design recommendation exists. For MVP planning:
- DB-01–DB-11 and DB-13–DB-23/25–26 carry the design directions and conservative constraints recorded in the dictionary and this document.
- DB-12 and DB-24 are deferred with publication media under PD-UX-03. Do not create Coach–Athlete media tables, upload/resolve RPCs, signed URL issuance or media Storage policies for MVP. Existing user-backups remains unchanged.
- DB-03, DB-10, DB-16 and the relevant portions of DB-20/23 remain dependent on authorized platform/Auth or Privacy/Legal evidence. D-05 blocks deletion/retention-sensitive production activation, not unrelated implementation planning.
- Same-author measurement correction/void is the conservative MVP contract until an explicit cross-author policy is approved. R-123 does not authorize personal-schedule deletion or timed-entry behavior.
- CoachProfile and AthleteProfile remain separate aggregates. No local profile field is automatically migrated or disclosed; exact allowlists must be explicitly approved before persistence/projection.

**P2 assessment: design baseline complete enough for implementation planning, subject to physical schema/RPC design and engineering validation.** This does not close runtime validation, approve executable SQL, or certify the target Supabase project. All DB-01–DB-26 implementation proof obligations remain traceable; deferred media is not an MVP blocker.


## 22. Invite-first identity-binding blocker (2026-12-18)

PD-UX-01 requires that a Pending invitation can exist before an AthleteProfile exists. The current SQL draft requires non-null `athlete_profile_id` on both the Customer mapping and invitation, with a composite FK between them. The current profile-first invitation lock order therefore cannot be assumed.

The schema/RPC design must be revised against the approved CA-03/CA-04 product contracts documented in `coach-athlete-first-slice-preparation.md`: Pending invitation anchored to immutable Coach-owned Customer context; mapping created only during verified acceptance (PD-UX-05); acceptance-time profile binding; same-normalized-email competing invitation correlation (PD-UX-04); uniqueness and lock order. Until then, the current DDL and transaction table are not implementation-ready.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.

**Security implication:** Customer ownership is revalidated server-side inside the acceptance transaction. A client-supplied Customer ID or prior invitation-time ownership check is insufficient. Failure must not leak profile existence and must not leave partial writes.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.

**Concurrency/security implication:** Resolve the Auth-linked Athlete identity without email-based profile discovery, serialize the active-relationship check against relationship creation/acceptance, and invalidate the same-email invitation group atomically. A concurrent acceptance must not produce two active relationships or partial invitation transitions.



## 12. Identity and invite-first security contract update

The authoritative CA-03/CA-04 contract is **docs/coach-athlete-ca03-ca04-implementation-contract.md**. Apply its Pending-invitation no-Profile/no-Mapping persistence model, immutable Coach/Customer/recipient context, acceptance-time Customer ownership validation, Auth-user-only profile resolution, mapping reuse/reactivation rules, same-email group invalidation and global transaction lock order.

RLS/grants remain least-privilege defense in depth. Client direct DML remains denied for identity, mapping, invitation and relationship lifecycle. Customer/profile existence must not be disclosed through list, inbox or error projections. No RLS, grants, RPC or concurrency behavior is runtime-verified by this documentation update; CA-01/CA-02 remain mandatory.


## Historical addendum — Identity and invite-first security contract update

The authoritative CA-03/CA-04 contract is **docs/coach-athlete-ca03-ca04-implementation-contract.md**. Apply its Pending-invitation no-Profile/no-Mapping persistence model, immutable Coach/Customer/recipient context, acceptance-time Customer ownership validation, Auth-user-only profile resolution, mapping reuse/reactivation rules, same-email group invalidation and global transaction lock order.

RLS/grants remain least-privilege defense in depth. Client direct DML remains denied for identity, mapping, invitation and relationship lifecycle. Customer/profile existence must not be disclosed through list, inbox or error projections. No RLS, grants, RPC or concurrency behavior is runtime-verified by this documentation update; CA-01/CA-02 remain mandatory.

## 23. Bounded identity/mapping physical-design closure — 2026-12-18

This section supersedes earlier DB-01–DB-05, DB-21–DB-23 and DB-26 recommendations only for the bounded CA-03/CA-04/CA-06/CA-07 slice. It does not mark the wider P2 database design complete.

The physical implementation target is **`docs/coach-athlete-ca03-ca04-rti-implementation-package.md`**. Its dispositions are:

| P2 issue | Bounded-slice disposition | Remaining evidence / wider scope |
|---|---|---|
| DB-01 mapping lifecycle | Stable mapping ID; permanent Coach/Customer history identity; explicit archive; exact in-place reactivation | PostgreSQL partial uniqueness and concurrency proof |
| DB-02 one active mapping per Coach/Athlete | Partial unique `(coach_user_id, athlete_profile_id) WHERE archived_at IS NULL` | Concurrent conflicting mapping tests |
| DB-03 Auth deletion lifecycle | NOT NULL Auth link with `ON DELETE RESTRICT`; no automatic unlink/relink; deletion workflow excluded | D-05 account deletion/retention policy and future orchestration |
| DB-04 composite FK | Retain only composite unique targets consumed by relationship FKs; remove unused redundant targets | Catalog validation against exact generated DDL |
| DB-05 invitation/Profile/Mapping FK | Pending invitation has immutable Coach + Customer + recipient only; no Profile/Mapping FK | PostgreSQL migration and state constraint tests |
| DB-21 state/timestamp integrity | Six-state invitation truth table with mutually exclusive terminal timestamps and server-only transitions | Exhaustive CHECK/transition tests |
| DB-22 idempotency replay | Minimal receipt (actor, operation, key, request hash, result code, optional resource ID); reauthorize resource projection | Concurrency, payload mismatch and post-revocation replay tests; retention remains D-05/privacy gated |
| DB-23 invitation normalization | Current Auth email from server-side `auth.users`; exact `lower(btrim(email))`; no alias folding | Pinned Supabase Auth runtime proof |
| DB-26 invitation delivery token | SHA-256 token hash in invitation; same-token resend material encrypted in server-only outbox using Vault-managed key + pgcrypto; no plaintext token | Vault/pgcrypto runtime proof, key lifecycle and D-09 provider activation |

The first slice uses dedicated `coach_athlete_audit_events`, `operation_idempotency`, `notification_outbox` and `athlete_coach_blocks` tables. It does not reuse the existing Critical-RLS `audit_events` or `idempotency_records` tables. The Athlete block command is part of the bounded identity/invitation slice under PD-UX-08; unblock behavior is not defined by the approved MVP baseline and remains future scope. Broader relationship revoke/freeze/archive remains CA-08.

**P2 scope status:** the identity/mapping physical target is specified for owner review. DB-01–DB-05, DB-21–DB-23 and the invitation-specific DB-26 contract are not runtime-verified. PD-UX-08 is adopted: mapped targets are checked at invitation creation; unmapped targets are checked after Auth-linked profile resolution at acceptance, with no email-based profile lookup. The block table and commands are included in the bounded RTI package; broader relationship revocation/freeze remains CA-08. Other DB-06–DB-20 and DB-24–DB-25 domains remain governed by their existing wider-scope dispositions. This addendum does not close P2 as a whole.
