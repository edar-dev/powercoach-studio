# Coach–Athlete — P3 Backend & Integration Design

**Status:** Design draft  
**Scope:** Server-side contracts and integration behavior only. No API, RPC, Edge Function, worker or provider implementation.

## 1. Purpose and boundaries

P3 translates the approved product behavior and P2 database/security design into implementation-neutral backend contracts. It specifies what each command/query must guarantee, not the exact deployed function signatures or framework.

The Flutter client is untrusted. It may request an operation but cannot establish actor identity, relationship membership, ownership, invitation validity or lifecycle permission. Server authorization is re-evaluated at operation time.

## 2. Domain command catalogue

| Domain | Command/query | Actor | Required behavior |
|---|---|---|---|
| Identity | Bind explicit Customer→AthleteProfile mapping during verified invitation acceptance | Backend transaction | Resolve/reuse or create AthleteProfile for authenticated verified recipient; bind only the Coach-owned Customer context; no Coach-supplied profile ID or profile discovery. Pending-invitation physical persistence and mapping archive/reactivation/cardinality remain design blockers; PD-UX-05 approves mapping creation only during verified acceptance, and same-normalized-email competition is approved |
| Invitations | Create invitation | Coach | Verify Customer ownership/state; persist immutable recipient/normalized email; enforce one Pending per Coach/Customer; if an exact mapping identifies the Athlete, check block and Active relationship; if no mapping exists, do not perform email-based profile lookup; seven-day expiry; idempotent |
| Invitations | List Coach invitations | Coach | Return only own invitations; never expose token |
| Invitations | List Athlete invitations | Authenticated Athlete | Return only invitations whose immutable normalized recipient matches the authenticated user's currently verified normalized email |
| Invitations | Accept invitation | Verified recipient | Recheck email, expiry and state; atomically activate relationship and invalidate competing Pending invitations |
| Invitations | Reject invitation | Verified recipient | Transition Pending→Rejected; no relationship created |
| Invitations | Revoke invitation | Inviting Coach | Transition Pending→Revoked; token immediately unusable |
| Relationships | Read/list | Coach or linked Athlete | Return only own relationship and permitted summary |
| Relationships | Block Coach | Athlete | Prevent future invitations; does not revoke active relationship |
| Relationships | Revoke relationship | Either party | Terminal Revoked state; freeze InProgress executions atomically |
| Relationships | Archive Coach view | Coach | Presentation/administrative archive only; no permission or data effect |
| Publications | Publish plan | Coach | Verify active relationship and Customer/source-plan ownership; capture immutable snapshot; allocate version atomically |
| Publications | Withdraw publication | Coach | Block new starts; existing InProgress may continue while relationship Active |
| Publications | List/detail/history | Coach or linked Athlete | Enforce relationship and historical visibility rules |
| Executions | Start/resume | Athlete | Explicit start only; return existing InProgress for same logical session; enforce publication/date/relationship eligibility |
| Executions | Save progress | Athlete | Validate lifecycle, row version, exercise/set invariants and active relationship |
| Executions | Complete | Athlete | Require every exercise Completed or Skipped; freeze content as Completed |
| Executions | Abandon | Athlete | InProgress→Abandoned; retain history; never resume |
| Executions | Correct completed execution | Athlete | Append-only correction revision; no direct mutation |
| Notifications | Read/mark read | Recipient | Own inbox only; idempotent read state |
| Media | Resolve publication media | Authorized Coach/Athlete | Authorize exact immutable revision before issuing short-lived signed URL |

This catalogue is a contract inventory, not evidence that these operations exist in the repository.

## 3. Command envelope

All mutating commands should have a consistent conceptual envelope:

- authenticated actor from Supabase Auth context;
- command-specific resource identifiers;
- payload limited to fields the actor may change;
- idempotency key for retryable mutations;
- expected row/version value for optimistic concurrency where aggregate updates are possible;
- correlation identifier for diagnostics.

The client must not submit an authoritative `actor_user_id`, Coach ID or Athlete ID. Resource identifiers are selectors, not proof of permission.

A successful command returns the canonical resource state or a stable operation result. A retry with the same idempotency key and same canonical payload returns the original logical result. Reusing the key with a different payload returns an idempotency conflict.

## 4. Typed error catalogue

| Error code (proposed) | Meaning | Client handling |
|---|---|---|
| `unauthenticated` | No valid authenticated actor | Re-authenticate |
| `forbidden` | Actor lacks permission for resource/operation | Show access denied; do not reveal resource details |
| `not_found` | Resource absent or intentionally hidden by authorization | Show unavailable state |
| `validation_failed` | Field or state invariant failed | Show field/domain validation |
| `invitation_expired` | Invitation expired server-side | Refresh inbox; do not retry accept |
| `invitation_not_pending` | Invitation is no longer actionable | Refresh state |
| `verified_email_required` | Auth email not verified | Direct user to account verification |
| `recipient_email_mismatch` | Verified email differs from invitation recipient | Explain account mismatch without exposing other data |
| `active_relationship_exists` | Athlete already has Active Coach | Show relationship conflict |
| `coach_blocked` | Athlete blocks new invitation from Coach | Show non-sensitive conflict |
| `publication_not_startable` | Withdrawn/superseded/outside dates/relation not active | Refresh publication status |
| `execution_already_in_progress` | Existing execution or concurrency winner exists | Resume canonical execution |
| `execution_frozen` | Relationship revocation froze execution | Read-only state |
| `execution_not_editable` | Completed/Abandoned or wrong lifecycle | Show immutable/history state |
| `version_conflict` | Optimistic row version mismatch | Reload and reconcile |
| `idempotency_conflict` | Key reused with different request | Treat as client defect; do not auto-retry |
| `rate_limited` | Abuse/rate limit reached | Back off and show retry guidance |
| `dependency_unavailable` | Email/media/provider dependency unavailable | Preserve domain state; retry asynchronous side effect where applicable |

Codes are proposed stable domain semantics. HTTP/PostgREST mapping and exact serialization are implementation decisions to document before coding.

## 5. Transaction boundaries

### Invitation creation
The product flow starts from a Coach-owned Customer and must not require a pre-existing AthleteProfile. A Pending invitation stores the immutable Coach-owned Customer context and recipient email; it does not require an AthleteProfile ID or mapping ID. PD-UX-05 explicitly requires that no mapping row be created at invitation time. The current SQL draft still cannot represent this lifecycle and is not implementable. The final contract defines Customer ownership checks, recipient canonicalization, no-self and Active-relationship checks where identity is knowable, and PD-UX-08 block behavior: check a block at invitation creation only when an exact mapping identifies the Athlete; otherwise do not perform email-based profile lookup and enforce the block after Auth-linked profile resolution during acceptance. One-Pending-per-Coach/Customer behavior, stable coordination/lock ordering, audit and email outbox intent are specified in the RTI package. A transaction-scoped coordination lock for the normalized recipient key is required to serialize competing invitation creation/acceptance; the exact PostgreSQL primitive and additional Customer-key locking remain design inputs. Email delivery remains asynchronous and outside the database transaction.

### Invitation acceptance
The accepted product rule defines competing invitations by immutable normalized recipient email (`lower(trim(email))`, case-insensitive; no alias folding). Acceptance must:
1. Require an authenticated user whose current Auth email is verified and normalizes to the invitation recipient.
2. Serialize on the normalized recipient-email key, then on the accepting Auth-user/profile key; the final lock order for invitation, Customer, mapping and relationship rows must be deterministic and documented.
3. Re-read and lock the winning invitation and every Pending invitation with the same normalized recipient value in deterministic order; recheck token, status and expiry.
4. Reuse only the AthleteProfile already linked to `auth.uid()`, or create and link exactly one profile under a unique Auth-user invariant. Email must never be used to locate an unlinked profile.
5. Bind/create the Customer mapping for the winning invitation and activate the relationship, subject to one-active-Coach-per-Athlete.
6. Mark the winning invitation Accepted and all other Pending invitations in the same normalized-email group Invalidated, with audit/outbox intent, in the same transaction.
7. Roll back profile creation/link, mapping, relationship and invitation transitions together on any failure.

Invitations sent to different normalized email addresses are not correlated before acceptance. The one-active-relationship invariant remains the backstop if a different-address invitation is later presented by the same Auth user. Behavior when an Active relationship already exists, and whether such a failed acceptance also invalidates its same-email Pending group, remains an explicit CA-03/CA-04 decision. The exact Supabase Auth normalization behavior must be verified on the pinned runtime before implementation.

### Relationship revocation
One transaction serializes against execution writes, marks relationship Revoked and sets `frozen_at` on all InProgress executions. The operation must have a documented lock order shared by execution mutations to avoid races/deadlocks.

### Publication
One transaction validates Coach ownership of source Customer/plan and Active relationship; resolves and validates snapshot; locks a stable relationship/source-plan key; allocates next version; inserts immutable snapshot and media references; supersedes prior current version; inserts in-app notification/outbox intent. Snapshot validation failure must abort publication.

### Execution mutation
One transaction locks the execution aggregate; validates current relationship and publication permissions, lifecycle state, row version and child ownership; applies all aggregate changes atomically. Completed execution content is immutable except through a correction command that appends a revision.

## 6. Asynchronous integration contracts

### Email invitation delivery
- Trigger: invitation-created outbox event.
- Payload: minimum required recipient, locale/template key, invitation URL/token delivery material and event identifier. Raw token is never exposed in general DB reads or logs.
- Delivery: at-least-once; provider message identifier and sanitized error category retained.
- Retry: bounded exponential backoff with jitter; distinguish transient from permanent failures.
- Expiry: delivery success does not extend the seven-day invitation validity.
- Resend: sends the same Pending invitation/token; does not reset expiry.
- Provider: vendor-neutral adapter; concrete provider, account, domain, sender and secrets remain external configuration (D-09).

### In-app notifications
- Events: invitation received and publication available, within approved MVP scope.
- Recipient and resource access are rechecked when opening the resource; notification existence is not authorization.
- Deduplicate by recipient + event ID.
- Avoid storing sensitive execution content or unnecessary personal data in payload.
- After revocation, resource access is denied even if an old notification remains visible.

### Media resolution
- Store a stable reference to the exact immutable object revision, not a long-lived public URL.
- Authorize relationship and resource access before issuing a short-lived signed URL.
- Never substitute a newer revision when the referenced object is unavailable.
- Revocation prevents issuing new URLs; already issued signed URLs remain valid until expiry unless provider supports revocation.
- Dedicated private bucket and object policy are a future implementation design requirement; do not reuse `user-backups`.

## 7. Audit and observability

Record security-relevant domain events: mapping created/changed, invitation created/revoked/accepted/rejected/expired/invalidated, relationship activated/revoked, publication published/superseded/withdrawn, execution started/completed/abandoned/frozen/revised, media access resolution failures and worker delivery outcomes.

Audit records should include event ID, actor where known, resource identifiers, timestamp, outcome and minimal non-sensitive metadata. Do not log invitation tokens, access tokens, signed URLs, service-role credentials, full execution notes or unnecessary personal data.

Operational metrics should cover:
- command success/failure and latency by command;
- authorization denials and validation conflicts;
- invitation acceptance/expiry/rejection rates;
- publication snapshot failures and version conflicts;
- execution start/save/complete conflicts;
- outbox queue age, attempts, terminal failures and expired leases;
- email delivery latency/failure categories;
- media authorization and storage failures.

Numeric SLOs remain deferred to D-07 and workload/infrastructure evidence.

## 8. Legacy compatibility contract

- Existing Customer CRUD remains on the current owner-scoped `coach_entities` path.
- New Athlete identity is not a Customer entity type.
- Existing WorkoutPlan remains the Coach source plan.
- Publication snapshots must be self-contained and versioned.
- Legacy `sessionExecutions` remain on the existing Coach path unless a record is explicitly proven migratable under approved rules.
- Do not infer InProgress timestamps, RPE, load unit, or performed-set facts from legacy data.
- No offline collaboration write outbox or realtime subscription is introduced in v1.
- New collaboration writes require authenticated online server authorization.

## 9. Backend acceptance scenarios

- Every command rejects anonymous callers and unrelated authenticated actors.
- A client cannot spoof actor identity by supplying another user ID.
- Invitation creation and acceptance are idempotent and safe under concurrent requests.
- Expired/revoked/rejected/invalidated invitations cannot be accepted.
- First successful acceptance invalidates all other Pending invitations with the same normalized recipient email atomically; different-address invitations are not assumed to belong to the same person.
- Revocation freezes InProgress execution and wins against racing writes according to transaction ordering.
- Withdrawal/supersession blocks new execution starts but allows existing InProgress continuation while relationship Active.
- Duplicate execution starts resolve to one canonical InProgress execution.
- Completed execution correction appends an immutable revision with target ownership validation.
- Outbox retries cannot be acknowledged by stale workers and do not duplicate logical notifications.
- Signed media URL is issued only after current authorization check.

## 10. Open integration decisions

| ID | Topic | Status |
|---|---|---|
| INT-01 | Exact RPC/API signatures and transport mapping | To be finalized with P2 schema and engineering conventions |
| INT-02 | Email provider, account, sender domain and secrets | External D-09 |
| INT-03 | Media source, attachment metadata, supported types/size limits | Approved immutable private media direction; technical contract to complete |
| INT-04 | Notification payload and localization contract | Specify in P3/P4; privacy-minimal |
| INT-05 | Numeric rate limits and abuse thresholds | Requires expected rollout/workload and provider constraints |
| INT-06 | Audit retention and deletion behavior | D-05 legal/privacy approval |
| INT-07 | SLO/alert thresholds | D-07 evidence required |

## 11. P3 exit checklist

- [ ] Command/query catalogue covers all approved journeys.
- [ ] Each command has actor, preconditions, authorization, atomic effects and typed errors.
- [ ] Transaction, lock, idempotency and optimistic concurrency contracts are explicit.
- [ ] Email, in-app, media and outbox integration contracts are complete.
- [ ] Audit, privacy-safe logging and observability requirements are documented.
- [ ] Legacy compatibility and online-only behavior are explicit.
- [ ] Open external/provider decisions are visible and not guessed.
- [ ] Contracts trace to product requirements and P2 entities/security design.

No backend code, Edge Function, RPC or provider configuration is created in P3.


## 12. Additional MVP domain contracts

The command catalogue above was initially weighted toward invitations, publications and execution. The approved baseline R-01–R-233 includes additional MVP domains. The following contracts are required; omitting them would make P3 incomplete.

### Profile
- Read/update own AthleteProfile; server derives actor and permits only approved Athlete-managed fields.
- Email changes remain within Auth provider verification; application profile update cannot bypass verified identity.
- Profile edits do not mutate Customer records, historical snapshots or existing publication content.
- Coach sees only the minimum fields needed for an Active relationship and approved features.

### Goals
- Coach creates/updates relationship goals while Active.
- Athlete reads goals and submits a proposal or change request; Athlete cannot directly mutate agreed goal fields.
- Coach accepts/rejects proposals; proposal history is retained.
- Goal statuses: Active, Achieved, Cancelled, OnHold. Achievement is not automatic; Achieved is immutable; reactivation from OnHold is explicit.
- Revocation removes former Coach access to Athlete personal/relationship-derived data according to the product authorization matrix.

### Measurements
- Coach records measurements only while relationship Active; Athlete reads own measurements and may record supported personal measurements.
- Measurement includes explicit type, value, unit, measured_at, recorded_at, author/provenance and optional notes.
- Corrections append a revision; logical voiding does not physically erase history.
- Statistics use effective corrected values and exclude voided measurements.
- No inferred units, interpolation or clinical threshold behavior.

### Statistics and progress
- Query descriptive statistics from execution/revision/measurement sources with explicit time-window boundaries and units.
- Athlete sees own statistics; Coach sees them only while relationship Active.
- Derived aggregates must be reproducible, invalidatable and rebuildable.
- Statistics failures must not block execution writes.
- No e1RM, normalization, clinical advice, automatic recommendations or cross-athlete comparison.

### Calendar and scheduling
- Read publication schedule and Athlete personal schedule separately.
- Coach schedule changes affect new publications only; published schedule is snapshot-bound.
- Athlete personal schedule is private and does not mutate Coach schedule or create execution.
- Past planned dates do not auto-create skipped/abandoned executions.
- Date-only values remain distinct from timestamps; UTC storage/local display rules follow R-125.

### Export and deletion
- Athlete requests and retrieves own export; export excludes Coach-private Customer data and other athletes' information.
- Deletion request follows Requested→UnderReview→Completed/Rejected with category-level decisions and audit.
- Deletion workflow covers DB, media, caches, exports, backups and restore reapplication.
- D-05 retention/legal approval remains required; no fixed retention periods are encoded by this contract.

### Feature activation and migration
- Capability and workflow feature flags are server-side, environment-aware and account-targetable as required by R-60.
- Disabled features cannot be reached through direct API/deep link.
- Enablement does not trigger implicit migration; disabling does not delete created data.
- Migration/backfill jobs are idempotent, report migratable/ambiguous/non-migratable records, and preserve legacy reads/data.
- Rollback does not require deleting data created by the new model.

## 13. Event routing contract (R-70–R-75)

| Business event | Recipient | Channel | Authorization / privacy rule |
|---|---|---|---|
| Invitation created | Athlete by email; in-app if account can be associated | Email + in-app | Minimum payload; token only in delivery channel |
| Invitation accepted/rejected/expired | Coach | In-app | Coach's own invitation only |
| Invitation revoked | Athlete if account-associated | In-app | No token disclosure |
| Publication/version created | Athlete | In-app | Resource reauthorized on open |
| Execution completed/corrected | Active Coach | In-app | No notification to former Coach |
| Relationship revoked | Counterparty | In-app | No personal execution data in payload |
| Publication withdrawn | Athlete | In-app | Opening rechecks current access |

Additional rules:
- Event creation is atomic with the business operation or uses an equivalently reliable transactional mechanism.
- Email is asynchronous; delivery failure does not roll back invitation creation.
- In-app state is Unread/Read; read state does not alter business state.
- Stable event IDs deduplicate retries.
- No push, digest or reminders in MVP.
- No execution details (sets/reps/load/RPE/notes) in email payloads.

## 14. API/query contract requirements

Every list/query contract must specify:
- actor and resource scope;
- stable ordering and pagination cursor;
- field-level projection (minimum necessary);
- authorization-safe not-found behavior;
- stale/empty/error semantics;
- filtering and time-window boundary rules;
- version/cursor behavior under concurrent inserts.

Every mutation contract must specify:
- authenticated actor from context;
- request validation and allowed fields;
- idempotency key and request hash;
- expected aggregate version where relevant;
- transaction/lock order;
- atomic domain effects and event creation;
- typed errors and safe retry/reconciliation behavior;
- audit fields and privacy-minimized metadata.



## 16. Aggregate command/query coverage reconciliation

This section closes the catalogue gap identified by the P2 field-level dictionary. It specifies required operation contracts, not concrete deployed RPC names or signatures. Each operation must use the common command envelope and typed error semantics above.

| Aggregate | Required commands | Required queries | Authorization and atomicity contract | Required verification |
|---|---|---|---|---|
| Athlete profile | Update allowlisted own profile attributes; link account only through invitation acceptance | Read own profile; read minimal relationship-authorized Coach projection | Athlete-only mutation; Auth email remains provider-managed; profile update never mutates Customer or snapshots | ID-002/008/009/010; field authorization tests |
| Preferences | Update own supported preference values | Read own preferences | Account/context ownership explicit; no effect on historical stored units or data | Preference isolation and persistence tests |
| Goals | Create/update/cancel/hold/achieve goal; explicit OnHold reactivation | List/detail goals scoped to relationship | Coach writes only while Active; Achieved immutable; all transitions versioned/audited | GOAL-001/004/005; invalid transition and concurrency tests |
| Goal proposals | Submit Athlete proposal; accept/reject proposal by Coach | List proposal history for authorized parties | Proposal is separate from agreed goal; acceptance applies approved change atomically; decision is single-winner | GOAL-002/003; duplicate and concurrent decision tests |
| Measurements | Record measurement; append correction; void measurement | List/detail measurement history; query effective values | Athlete self-recording only where supported; Coach writes while Active; corrections append-only; void is logical | MEAS-001–005; unit/provenance/revision tests |
| Statistics | No canonical write command; rebuild projection is worker-only if materialized | Athlete statistics; Active Coach statistics; time-windowed metric queries | Derived from executions/revisions/measurements; reauthorize each query; never block execution writes | STAT-001–006; deterministic rebuild and revocation tests |
| Publication calendar | No independent mutation beyond publication creation/republish | Read schedule captured by publication version | Coach schedule is immutable snapshot data; schedule change requires republish | CAL-001/002; snapshot and date-only tests |
| Athlete personal schedule | Create/update/remove own personal schedule entry where product contract allows | List own schedule by date window | Separate from Coach-published schedule; private to Athlete; cannot create execution | CAL-003/004; isolation and timezone tests |
| Export | Request export; cancel only if state contract permits; worker claim/build/complete/fail | Read own export job status; download own completed artifact | Scope fixed to requesting Athlete; artifact access reauthorized and expires; no Customer/other-Athlete data | EXP-001/002; scope, expiry and unauthorized-download tests |
| Deletion | Submit request; authorized reviewer records disposition/decision; worker executes approved category actions | Read own request status; restricted reviewer queue | State Requested/UnderReview/Completed/Rejected; D-05 governs retention/legal holds; restore must reapply deletion decisions | DEL-001–003; category propagation and restore tests |
| Notifications | Mark own notification read; no client event creation | Paginated own inbox | Recipient-only; read state does not mutate business event; opening target reauthorizes | NOT-001–005; dedup and stale-resource tests |
| Media | Upload initiation/finalization through authorized server contract; resolve exact publication revision | List only publication-bound media metadata | Private object, non-reused key, immutable revision; authorization before signed URL issuance; revoke prevents new URLs | MED-001–006; cross-user and URL expiry tests |
| Feature activation | Authorized operator changes environment/account rollout assignment | Server-side capability/flag evaluation | Default deny; direct API/deep link denied when disabled; flag does not itself grant resource access | MIG-005; disabled API and environment isolation tests |
| Migration/reconciliation | Worker/operator starts idempotent migration batch and records disposition | Read batch counts, ambiguous/non-migratable records and failures | Preserve legacy IDs/data; no fabricated facts; repeat/retry safe; rollback/forward-repair explicitly controlled | MIG-001–004; interruption and legacy regression |
| Audit/idempotency/outbox | Server-only event/audit append; outbox claim/ack/retry/redrive | Restricted operational views and non-sensitive operation receipt | No general client table access; idempotency replay reauthorizes resource-bearing output; lease token fences stale workers | IDEM-001–003; OPS-001–004 |

### 16.1 Common serialized result and error contract

The API boundary must expose a stable, versioned result envelope independent of PostgREST/SQL internals.

For successful commands, the conceptual response contains:
- operation identifier/correlation identifier;
- command result classification (created, updated, accepted, already-applied or canonical-existing result as appropriate);
- canonical resource identifier(s);
- aggregate version where concurrency applies;
- server-confirmed state projection limited to fields the actor may currently read.

For failures, the conceptual response contains:
- stable domain error code from §4;
- safe user-facing message key or localized message supplied by the client;
- field-level validation details only when safe;
- retryability classification;
- correlation identifier;
- current canonical version/state only when the caller is still authorized to read it.

Never expose SQL text, constraint names, table names, RLS policy details, stack traces, token hashes, raw secrets or unfiltered provider errors. A hidden/not-authorized resource must not be distinguishable from a nonexistent resource where that would enable enumeration.

### 16.2 Pagination and time-window contract

All potentially unbounded history/list queries must define:
- stable total ordering with a unique tie-breaker (for example event timestamp plus immutable ID);
- opaque cursor bound to query/filter/sort context;
- bounded page size and server-enforced maximum;
- cursor behavior when rows are inserted or access changes between pages;
- field projection and authorization re-evaluation per page;
- deterministic empty, stale-cursor and invalid-filter outcomes.

Time-range queries must define the event timestamp used and use explicit half-open boundaries `[from, to)` unless a requirement specifies otherwise. Date-only calendar filters remain local-calendar concepts and must not be converted into UTC instants without an explicit timezone rule. Statistics use completion time for completed-session metrics and measured_at for measurement trends; other metric timestamp choices must be specified per metric.

### 16.3 Transaction and lock-order reconciliation

The following order is the current design baseline and must be reconciled against actual FK access and all mutation paths before implementation:

1. Invitation creation/acceptance: normalized recipient-email coordination key → (for acceptance) Auth-user/profile coordination key → invitation rows in deterministic ID order → Customer/mapping/relationship rows in deterministic ID order. Invitation creation must also serialize the Coach/Customer pending-invitation uniqueness key. The exact PostgreSQL lock primitive, lock-key collision properties and final FK-driven order require CA-01/CA-02 validation; do not retain the old AthleteProfile-first order because a profile may not exist when an invitation is created.
2. Relationship revocation: relationship row → execution rows in deterministic ID order; execution mutation must acquire relationship authorization/coordination before execution row to serialize against revocation.
3. Publication: relationship row → stable source-plan/Athlete version coordination key → current publication row(s) in deterministic order.
4. Execution start/resume: relationship row → publication row → canonical InProgress execution lookup/insert.
5. Execution save/complete/abandon: relationship row → execution row → child rows in deterministic order.
6. Execution correction: relationship row → completed execution row → target child row → revision sequence allocation.
7. Goal/proposal: relationship row → goal row → proposal row; proposal acceptance and direct goal mutation must serialize on the same goal coordination row.
8. Measurement correction/void: relationship row when Coach-authorized → measurement row → revision sequence allocation.
9. Outbox: claim rows with atomic lease acquisition; no business transaction may hold database locks while making an external provider call.
10. Export/deletion: request/job row and subject-level coordination mechanism; destructive category actions must be restartable and idempotent.

This is a candidate lock-order contract, not a proof of deadlock freedom. Any implementation that needs a different order must document the conflict graph and concurrency tests before changing it.

### 16.4 P3 closure checks added

- [ ] Every P2 aggregate has at least one authorized command/query contract or is explicitly derived/read-only.
- [ ] Profile/preferences field allowlists reconcile with P2 dictionary and P4 forms.
- [ ] Goal/proposal and measurement state transitions have complete typed errors and concurrency rules.
- [ ] Calendar distinguishes publication snapshot from Athlete personal schedule.
- [ ] Export/deletion commands include artifact authorization and restore reapplication.
- [ ] Statistics formulas, timestamp boundaries, effective corrections and void semantics are deterministic.
- [ ] Feature flag and migration operations are server-side and operator/worker scoped.
- [ ] Every list has cursor ordering, page bounds and authorization-safe stale cursor behavior.
- [ ] Every mutation has actor derivation, lock order, idempotency, aggregate version, audit and event effects.
- [ ] The access matrix covers every resource and derived projection after relationship revocation.

## 17. P3 traceability and exit criteria

The command/event catalogue must map at minimum:
- R-60–R-65: feature activation, migration and compatibility;
- R-66–R-69, R-151–R-162: outcome-unknown recovery, concurrency, typed errors and client reconciliation;
- R-70–R-75: event routing and delivery;
- R-76–R-82: profile ownership, export and deletion;
- R-83–R-90: descriptive statistics;
- R-91–R-98: capability navigation, dashboards, search and deep links;
- R-99–R-117: exercise catalog and full snapshot contract;
- R-118–R-127: calendar and scheduling;
- R-128–R-140: goals and measurements;
- R-163–R-220: testing, performance, observability, recovery and integration contracts;
- R-224–R-233: MVP scope, dependency sequencing and acceptance.

P3 remains open until each command/query/event has a testable acceptance contract and is reconciled with P2 schema and P4 UX.


## 18. P2–P3–P4 reconciliation amendments

1. **CoachProfile:** add own-profile read/update and query contracts. Server derives Coach actor; fields are allowlisted; no CoachProfile field is automatically exposed to Athletes. Map to the dedicated Coach profile surface in P4.
2. **Preferences:** enumerate shared theme, relevant display units, supported display preferences, context-specific navigation/last context and UI language. Each declares account/context scope and synced/local persistence. No granular notification-preference operation is allowed in MVP (R-149). Preferences never authorize access.
3. **Goals:** quantitative and descriptive goals are both supported. Numeric initial/target values and unit are optional; validate them as a compatible group. Preserve R-130 fields and keep proposals as separate historical records.
4. **Measurements:** define type/unit/precision catalogue for R-134 before schema commitment. Provenance records manual/import as R-133 specifies; it does not authorize external fitness-provider integration. Athlete self-recording remains limited to R-135.
5. **Statistics:** add measurement trend grouping by type/unit/time, missing-date behavior and compatible comparison rules from R-137/R-138. Use corrected effective values, exclude voided records and avoid clinical thresholds. Export includes measurement revisions and provenance per R-140.
6. **Personal schedule:** do not expose generic delete or timed-entry operations until R-123 is refined. Define only supported create/update behavior; personal entries remain private and cannot create executions.
7. **Calendar:** retain Coach working schedule, immutable publication schedule snapshot and private Athlete personal schedule as distinct concepts. Coach calendar shows own publications; Athlete calendar shows own publications plus separately labeled personal schedule. Appointment booking and automatic reminders remain excluded.

### 18.1 P3 reconciliation verification additions
- [ ] CoachProfile and AthleteProfile are separate aggregates and projections.
- [ ] Preference ownership/sync matrix is complete; no notification preferences are introduced.
- [ ] Descriptive goals accept no numeric values; quantitative goals validate value/unit compatibility.
- [ ] Measurement type/unit/precision catalogue covers R-134 and custom types.
- [ ] Measurement trends/comparisons implement R-137/R-138 and exclude voided records.
- [ ] Export contains measurement revisions and all R-140 provenance fields.
- [ ] Personal schedule operations do not exceed R-123.

## 19. Core command contracts: identity, invitation, publication and execution

This section makes critical commands testable without choosing deployed RPC names, SQL signatures or transport paths. All operations use the common envelope and serialized result/error contract above.

### 19.1 Identity and mapping commands

| Operation | Client input | Server checks and effects | Result / errors |
|---|---|---|---|
| Bind mapping during verified invitation acceptance | Invitation ID and idempotency key; no client-supplied AthleteProfile ID | Resolve/reuse or create the profile for the authenticated verified recipient; check PD-UX-08 block; bind the Coach-owned Customer context and activate the relationship atomically only if not blocked. | Canonical mapping/relationship result; typed identity/mapping conflict |
| Archive mapping | Mapping ID, expected version, idempotency key | Coach owner; archive only mapping; no relationship revocation; audit | Archived state; forbidden, version_conflict |
| Reactivate mapping | Mapping ID, expected version, idempotency key | Coach owner; verify Customer still owned/valid and no other active mapping; reuse same mapping ID | Active state; active_mapping_exists, version_conflict |

### 19.2 Invitation and relationship commands

| Operation | Client input | Atomic validation/effects | Result / errors |
|---|---|---|---|
| Create invitation | Owned Customer ID, recipient email, optional message, idempotency key | Derive Coach; verify Customer owner/type/not-deleted; do not require a Coach-selected AthleteProfile. If an exact existing mapping identifies the target, check block/Active relationship and reject generically; otherwise do not perform email-based profile lookup. | Invitation ID, expiry, delivery state; typed ownership/validation/rate-limit errors |
| Resend invitation | Invitation ID, idempotency key | Coach owner; Pending and unexpired; same token/expiry; append delivery attempt/outbox only; rate-limit | Delivery attempt state; invitation_not_pending, invitation_expired, rate_limited |
| Revoke invitation | Invitation ID, expected version, idempotency key | Coach owner; Pending only; revoke and invalidate token atomically; event for account-associated recipient | Revoked state; invitation_not_pending, version_conflict |
| List Coach invitations | Cursor, page size, optional lifecycle filter | Coach-only projection; stable sort/cursor; no raw token/hash | Paginated records |
| List Athlete inbox | Cursor, page size | Verified Auth email read server-side; exact normalized recipient match; no broad email query; no token hash | Minimal paginated inbox |
| Accept invitation | Invitation ID, idempotency key | Verified Auth user/email; serialize by normalized recipient email then Auth user ID; lock winning and same-normalized-email Pending invitations in deterministic order; verify Pending/unexpired/email match/no Active relationship; create/link profile only once; bind winning Customer mapping; activate relationship; accept winner and invalidate same-email competitors atomically; audit/event | Relationship ID/state; verified_email_required, recipient_email_mismatch, invitation_expired, invitation_not_pending, active_relationship_exists |
| Reject invitation | Invitation ID, idempotency key | Verified recipient; Pending/unexpired; transition terminal and notify Coach atomically | Rejected state |
| Block Coach | Relationship ID, idempotency key | Derive Athlete from auth.uid and Coach from authorized relationship; append Athlete-owned block history; no block disclosure; does not revoke current relationship | Block state |
| Revoke relationship | Relationship ID, expected version, idempotency key | Either party; lock relationship before executions; serialize against execution writes; set Revoked actor/time and freeze every InProgress execution; notify counterparty only if associated | Revoked state/frozen count; forbidden, version_conflict |
| Archive relationship | Relationship ID, expected version, idempotency key | Coach party; only after Revoked; administrative visibility only | Archived view state |

### 19.3 Publication commands and queries

| Operation | Client input | Atomic validation/effects | Result / errors |
|---|---|---|---|
| Validate preview | Source plan ID, target relationship/Athlete, optional validity dates, media revision IDs | Coach owns Customer/plan; relationship Active; resolve references; detect lossy codec defaults/future schema; validate hierarchy, IDs, order, groups, ranges, units, durations and required media references | Validation report only; no persisted publication |
| Publish | Source plan ID, relationship ID, optional starts_on/ends_on, validated media revision IDs, idempotency key | Revalidate server-side; lock relationship + stable source-plan/Athlete version key; allocate monotonic version; persist full immutable snapshot/media references; supersede prior current version; create notification event atomically | Publication ID/version; forbidden, relationship_not_active, validation_failed, version_conflict |
| Republish | New source plan revision and same audience | Always creates new version; never mutates prior snapshot; executions remain on prior version | New publication version |
| Withdraw | Publication ID, expected version, idempotency key | Coach owner; Published only; blocks new starts; existing InProgress may continue while relationship Active; notify Athlete atomically | Withdrawn state; publication_not_withdrawable, version_conflict |
| List/detail/history | Cursor, filters, publication ID | Coach-owned or Athlete-assigned scope; immutable historical snapshot; execution separately authorized | Paginated/detail projection |

Snapshot validation must treat successful codec decoding as insufficient evidence of completeness. The mapper detects defaults/fallbacks that could fabricate or omit prescription facts. Unsupported future envelope versions and unresolved required references reject publication. Optional product fields remain optional.

### 19.4 Execution and correction commands

| Operation | Client input | Atomic validation/effects | Result / errors |
|---|---|---|---|
| Start/resume | Publication ID, stable session key, idempotency key | Athlete owns publication; relationship Active; publication Published and within validity; session exists in exact snapshot; lock relationship→publication→execution; return existing InProgress or create one | Execution ID/version; publication_not_startable, execution_already_in_progress |
| Save execution | Execution ID, expected row version, allowed changed exercise/set fields, idempotency key | Athlete owns; relationship Active; execution InProgress/not frozen; parent lock; validate child ownership, statuses and performed-set constraints; atomic update/version increment | Canonical execution projection/version; execution_frozen, execution_not_editable, version_conflict |
| Complete | Execution ID, expected version, idempotency key | Same authorization/lock; every exercise Completed or Skipped; Skipped has zero performed sets; Completed may have zero or more; D-06 set constraints; atomically Completed timestamp and immutable content | Completed state; validation_failed, version_conflict |
| Abandon | Execution ID, expected version, idempotency key | InProgress only; terminal Abandoned; preserve data; no resume or completion | Abandoned state |
| Correct completed execution | Execution ID, target type/ID, allowlisted field path, old/new values, optional reason, idempotency key | Athlete owns Completed execution; relationship lock; target belongs to same execution; compare expected value/version; append-only revision sequence; never mutate original facts | Revision ID/effective projection; execution_not_editable, validation_failed, version_conflict |

### 19.5 Authorization and event effects

- Actor identity is derived from Auth or restricted worker identity. No caller-supplied actor/Coach/Athlete ID is authoritative.
- Event creation occurs in the same transaction as the successful business transition. Event routing/payload is server-derived from R-71; delivery is asynchronous.
- Resource-bearing idempotency replay rechecks current authorization. Replay after revocation cannot return execution/profile/measurement data to former Coach.
- Every query declares cursor, stable sort, page bound, filters, projection, stale cursor behavior and hidden/not-found semantics.
- No direct authenticated DML on domain tables. Client writes are narrow command operations only.

### 19.6 P3 closure additions

Every operation above must be represented in command catalogue, typed error table, lock-order table, event matrix, P2 constraint/RLS intent and test catalogue. Exact RPC names and SQL parameter types are implementation design artifacts, not product requirements, and must follow physical design review.

## 20. Existing preference/profile compatibility decisions

The repository settings inventory is recorded in P2 §9. P3 must preserve these boundaries:
- Locale is the only existing setting currently evidenced as a plausible account-level preference; it is local and included in backup export, so do not claim remote cross-device sync until the sync/restore contract is verified.
- Existing notificationsEnabled must not disable mandatory Coach–Athlete in-app notifications or invitation email (R-149). No new notification preference operation is exposed.
- Legacy calendar reminder toggles/lead hours do not activate Coach–Athlete reminders; R-127 excludes reminders from this MVP.
- Workout-builder, maximal-rounding, pinned/recent exercise and Coach-tools settings remain Coach-context settings and do not enter Athlete preferences.
- Existing local Coach profile fields are candidates, not an approved remote field list. CoachProfile read/update must not migrate them implicitly; Auth email remains provider-managed and subscriptionPlan is excluded.
- Theme persistence source is not established by the inspected settings repository; inspect the current theme controller/provider before defining storage.

## 21. Remaining MVP aggregate operation contracts

This section expands §16's aggregate coverage table into operation-level contracts for the non-core aggregates. It does not choose SQL identifiers or authorize executable migrations.

### 21.1 CoachProfile and preferences

| Operation | Actor/input | Authorization and behavior | Result / conflict |
|---|---|---|---|
| Read own CoachProfile | Authenticated Coach | Return only fields in approved CoachProfile allowlist; no local-profile migration implied | Minimal profile projection |
| Update own CoachProfile | Authenticated Coach; allowlisted fields + expected version + idempotency key | Derive owner from Auth; reject internal IDs/Auth email/subscriptionPlan; no Athlete disclosure by default | Updated version; validation_failed/version_conflict |
| Read own preferences | Authenticated user; optional context | Return only supported preference values with account/context and synced/local metadata | Preference projection |
| Update preference | Authenticated user; preference key/value + expected version where synced | Key allowlist; validate type/enum; preferences never authorize; local-only values never sent as remote writes | Updated preference; unsupported_preference/validation_failed |

R-149 is a hard boundary: no notification-preference mutation exists. Existing legacy notificationsEnabled cannot disable Coach–Athlete mandatory notification events. R-127 excludes reminder controls.

### 21.2 Goals and proposals

| Operation | Actor/input | Authorization and transaction | Result / errors |
|---|---|---|---|
| Create goal | Active Coach; relationship ID, approved goal fields, idempotency key | Derive Coach; lock relationship; validate descriptive/quantitative form; create initial state/history/audit | Goal ID/version |
| Update goal | Active Coach; goal ID, changed allowlisted fields, expected version | Lock relationship then goal; reject immutable fields/state conflicts; append state/audit event | Canonical goal/version; version_conflict |
| Transition goal | Active Coach; goal ID, target status, expected version | Allow only approved transitions; Achieved immutable; OnHold→Active explicit; Cancelled reactivation not allowed | New status; invalid_transition/goal_terminal |
| Submit proposal | Athlete; relationship ID, optional goal ID, proposed change, idempotency key | Athlete must be linked party; preserve agreed goal unchanged; validate proposal schema; append history | Proposal ID/status |
| Accept/reject proposal | Active Coach; proposal ID, expected goal/proposal version, decision | Lock relationship→goal→proposal; one decision winner; acceptance validates and applies goal change atomically; rejection changes proposal only | Decision and goal version; proposal_decided/version_conflict |
| Read goals/proposals | Either party | Athlete own history; Coach only while relationship Active; stable cursor and role-specific projection | Paginated history |

### 21.3 Measurements and revisions

| Operation | Actor/input | Authorization and transaction | Result / errors |
|---|---|---|---|
| Record measurement | Athlete own supported measurement or Active Coach; type/value/unit/measured_at/provenance/optional notes | Validate type/unit catalogue; derive author; record measured_at separately from server recorded_at; never infer missing values | Measurement ID/version |
| Correct measurement | Original authorized author/role per product policy; measurement ID, changed fields, expected version, reason optional | Lock relationship if Coach-scoped then measurement; append-only revision; preserve old/new including null; no in-place overwrite | Revision ID/effective projection |
| Void measurement | Authorized actor; measurement ID, expected version, reason optional | Logical void with actor/time; append-only disposition; statistics exclude effective record | Voided state; already_voided/version_conflict |
| Read history/effective values | Athlete own; Coach while Active | Reauthorize each page/query; return original + revision provenance; void status explicit | Stable cursor/effective projection |

The product baseline does not define whether Athlete or Coach can correct/void a measurement created by the other party. Until that author/ownership rule is approved, commands must enforce same-author correction/void and the affected cross-author operation remains blocked; do not broaden mutation rights by inference.

### 21.4 Statistics

Statistics are read-only queries over canonical publications, executions/revisions and measurements. No client write command exists.
- Session counts distinguish Completed, Abandoned and InProgress; frozen executions remain InProgress and are not Completed.
- Completed-session frequency is grouped by an explicit period/time window; no empty period is converted to a zero performance value.
- Performed set count and reps use performed rows only. Load-volume is sum(reps × load) only where both exist, grouped by explicit unit; no-load sets contribute no load-volume.
- Actual load and RPE are displayed only where recorded; do not infer missing values or define an unapproved average.
- Completed/Skipped adherence remains distinguishable by prescribed exercise/session; extra exercises are separate and do not inflate prescribed adherence.
- Exercise history and prescription-vs-execution use exact publication snapshot and effective corrected values; voided data excluded.
- Comparison requires same exercise/variant and compatible units; bodyweight/non-quantifiable work remains separate. No e1RM, normalization, variant conversion, clinical threshold or recommendation.

Every statistics query includes time-window boundary semantics, source event timestamp, unit, grouping, authorization and cursor behavior. Statistics failure is isolated from execution writes.

### 21.5 Calendar and personal schedule

| Operation | Actor/input | Authorization and behavior | Result / errors |
|---|---|---|---|
| Read publication schedule | Athlete or Coach | Projection derives from exact immutable publication snapshot; Coach own publications, Athlete own publications | Paginated date window |
| Read personal schedule | Athlete | Own private entries only; separate from publication schedule | Paginated date window |
| Create/update personal entry | Athlete; only fields confirmed by R-123 | Private to Athlete; cannot mutate publication or create execution; use optimistic version if mutable | Entry/version |
| Delete personal entry | Not exposed in initial contract | R-123 does not define deletion semantics | No operation until product contract clarified |

Date-only values remain date-only; zoned date-times retain zone semantics; system timestamps UTC. Past planned dates only indicate overdue and never create execution or status transition.

### 21.6 Export and deletion

| Operation | Actor/input | Authorization and behavior | Result / errors |
|---|---|---|---|
| Request export | Athlete; scope version/idempotency key | Scope fixed to own profile/publications/executions/revisions/measurements/relationship history; excludes Customer/other-Athlete data | ExportJob ID |
| Read export status | Requesting Athlete | Own job only; stable state/progress/failure projection | Job state |
| Download export | Requesting Athlete; job ID | Completed, unexpired artifact only; fresh authorization and short-lived access; never public URL | Download grant; export_not_ready/export_expired |
| Submit deletion request | Athlete; request idempotency key | Create Requested state; no immediate destructive cascade | DeletionRequest ID |
| Review/decide deletion | Restricted reviewer role; request ID, category dispositions, decision | Not a general Coach capability; D-05 approved basis/hold required; audit actor/outcome | UnderReview/Completed/Rejected |
| Execute approved deletion | Restricted worker; request/category cursor | Idempotent category actions across DB/media/cache/exports/backups; ledger persists for restore | Category outcome ledger |
| Read deletion status | Requesting Athlete | Own request only; no disclosure of reviewer-only metadata | Request status |

No public cancel-export operation is specified. Deletion disposition cannot be finalized before D-05.

### 21.7 Media and operational commands

- Media upload initiation validates source ownership, publication/relationship context and approved asset type/size; object key is server-generated and never reused.
- Finalization verifies object existence, checksum/metadata allowlist and immutable revision identity before publication can reference it.
- Resolve-media authorizes exact publication revision and current relationship state before issuing a short-lived signed URL.
- Feature assignment changes are restricted to operator role, environment-scoped and audited; capability evaluation is server-side and default-deny. Feature assignment never grants resource authorization.
- Migration batch start/status/retry are restricted to operator/worker identity; per-record disposition is idempotent and reports processed/migrated/skipped/failed/ambiguous counts.
- Outbox claim/ack/retry/dead-letter/redrive are worker/operator-only; current lease fencing token required for every state transition. External provider calls never occur inside the DB transaction.

### 21.8 Additional typed domain errors

Add the following stable semantic codes to §4 as applicable: unsupported_preference, unsupported_measurement_type, unsupported_measurement_unit, measurement_already_voided, goal_terminal, invalid_goal_transition, proposal_decided, export_not_ready, export_expired, deletion_review_required, feature_disabled, media_revision_unavailable, stale_cursor, and worker_lease_lost. Transport/HTTP mapping remains a technical adapter concern.

## 22. Feature assignment and correction allowlist contracts

### Feature assignment evaluation
- Input is a feature key and authenticated account context; environment is derived from server deployment configuration, never client input.
- Evaluation order: environment enabled → account/cohort assignment → default-deny if no matching enablement → independent capability and resource authorization.
- An enabled flag never grants access to a publication, relationship, execution or profile.
- Operator mutation requires a restricted operator identity, audit event and explicit environment scope. Billing entitlements are not a feature-flag source.
- Cache lifetime and invalidation must be bounded and documented; disabling a feature blocks new operations server-side while preserving existing data for later controlled read/rollback.

### Execution correction path allowlist
The recommended DB-08 paths are limited to exercise status/notes and performed-set reps/load_value/load_unit/RPE/notes/logical void. The server validates target ownership and the field path against the target type, then appends the revision. No arbitrary JSON patch, identity/path mutation, timestamp change or publication snapshot mutation is allowed. Null and void are distinct. A corrected value is effective for statistics; a logically voided set is excluded, while original/revision history remains auditable.



## 20. Adopted identity, disclosure and media scope contracts (2026-12-17)

### 20.1 Invitation acceptance: resolve-or-create AthleteProfile
1. Authenticate the recipient and require a verified Auth email matching the normalized invitation recipient.
2. Lock the AthleteProfile/Auth-link coordination key and the invitation using the documented global lock order.
3. Revalidate Pending state and expiry; after Auth-linked profile resolution, check block and Active relationship before mapping/relationship writes; enforce no-self relation.
4. Resolve the unique AthleteProfile already linked to `auth.uid()`. Reuse it if present.
5. If none exists, create one new AthleteProfile linked to `auth.uid()` in the same transaction. The transaction must enforce uniqueness and rollback the profile if relationship activation fails.
6. Never search for or claim an unlinked profile by email/name/phone. Ambiguous or unlinked historical profiles are not exposed; manual resolution is outside MVP.
7. Complete relationship activation, winning invitation consumption, competing Pending invalidation and audit/outbox intent atomically.
8. Same idempotency key and payload returns the canonical prior result. Concurrent acceptance attempts produce at most one Active relationship and one AthleteProfile per Auth user.

Proposed stable errors: `athlete_profile_link_conflict` for an impossible/competing link state; `invitation_not_actionable` for a stale or non-Pending invitation. Do not disclose whether an unrelated unlinked profile exists.

### 20.2 Invitation disclosure projection
- Coach invitation projection contains only optional `coach_display_name` when explicitly configured for invitation disclosure.
- Missing value produces generic copy (for example, “A Coach using PowerCoach Studio invited you”), not Auth email or other profile data.
- Exclude phone, bio, avatar, website, subscription, Customer name/notes and Athlete personal data from email and invitation payloads.
- Email is notification/delivery only; all authorization and verified-email checks occur in the authenticated application.

### 20.3 Publication media MVP exclusion
Media upload, media listing, media resolution, signed URL issuance and related Storage configuration are out of MVP. No media-specific command/query or task is to be implemented for this release. Existing backup Storage remains unchanged. Future media support requires a new scope decision and the private immutable-revision contract already documented in P2.

### 20.4 BASE traceability
BASE-001–BASE-106 are the adopted canonical early requirement inventory. Preserve the source section provenance and link individual statements to command/query contracts and verification IDs. Legacy R-01–R-59 are not aliases and must not be used to infer missing acceptance criteria.


**Identifier clarification:** `PD-UX-01`–`PD-UX-03` identify product decision gates. They are distinct from the P4 screen inventory IDs `UX-01`–`UX-24`.

## 22. Final P3 contract reconciliation (2026-12-18)

### Measurement correction and void authorization
Until a product decision explicitly grants cross-author correction, only the original author may correct or void a measurement. A Coach may record a measurement for an Athlete only while the relationship is Active; the Athlete may record only the supported self-recording subset. A different author cannot mutate or void the record. The API must return a typed authorization/conflict outcome without disclosing unrelated records. Corrections append old/new values including explicit null; void is a terminal auditable disposition and removes the effective value from statistics. This is a conservative permission boundary, not a new product capability.

### Personal schedule boundary
R-123 authorizes a private Athlete schedule distinct from Coach publications. The initial command surface is limited to the explicitly defined create/update fields. Delete, timed-entry granularity and free-text notes are not exposed because the product baseline does not define them. Date-only values remain date-only; they are not converted through UTC. A personal entry cannot create, complete, skip or mutate a workout execution or publication.

### Profile and preference boundaries
CoachProfile, AthleteProfile and Coach Customer are separate aggregates. Auth email remains provider-managed. Candidate local Coach fields are not automatically persisted remotely or disclosed to Athlete. Preference writes use an explicit key allowlist and account/context + local/synced classification; no preference grants authorization and no notification preference operation exists. Locale may remain local until remote sync is explicitly evidenced. Theme reuses the existing source of truth after controller/provider inspection; no duplicate key is introduced.

### Media exclusion
No publication media command/query, upload, listing, resolver, signed URL or Coach–Athlete Storage policy is part of MVP. Existing backup Storage remains unaffected. Any future media capability requires an approved scope change.

### P3 planning exit
The command/query catalogue, state/error/event/lock-order contracts and conservative boundaries are sufficient to decompose implementation work. Exact RPC names/SQL types, physical constraints, provider wiring and runtime proofs are implementation design/engineering outputs. P3 is **design-complete for implementation planning**, not implemented or runtime-verified. The earlier P3 exit checklist remains a historical review checklist; no box is treated as evidence of test execution.


### PD-UX-06 — Customer unavailable or no longer Coach-owned at acceptance

**Status:** Approved by the Project Owner on 2026-12-18.

If the Customer referenced by a Pending invitation has been deleted or is no longer owned by the inviting Coach when acceptance is attempted, acceptance must fail closed. The invitation must transition to `Invalidated` atomically. The failed attempt must create or link no AthleteProfile, create no Customer–Athlete mapping, activate no Coach–Athlete relationship, and leave no partial side effects. This rule applies even when the recipient's Auth email is verified and matches the immutable normalized invitation recipient.

The ownership/state check is performed as part of the authoritative acceptance transaction. No profile resolution/linking or mapping creation may occur before this check succeeds. This is a product lifecycle decision; physical schema, transaction implementation, lock ordering and runtime verification remain technical work.

**Acceptance command outcome:** When the Customer is missing or no longer Coach-owned, return a non-success outcome, atomically transition the invitation to `Invalidated`, and commit no profile link, mapping, relationship or acceptance side effect. Exact public error projection remains subject to privacy-safe API design.


### PD-UX-07 — Existing active relationship blocks acceptance and invalidates same-email pending invitations

**Status:** Approved by the Project Owner on 2026-12-18.

If verified invitation acceptance resolves to an Athlete identity that already has an Active Coach–Athlete relationship, acceptance must be rejected. The existing Active relationship remains unchanged. No new AthleteProfile is created or linked, no Customer–Athlete mapping is created, and no new relationship is activated. As part of the same atomic outcome, every other Pending invitation in the same normalized-recipient-email group, including the attempted invitation, transitions to `Invalidated`.

This rule applies only after the accepting Auth user has been authoritatively resolved to the Athlete identity; email matching alone must not be used to discover or claim an unlinked AthleteProfile. The competing-invitation group is determined using the approved `lower(trim(email))` comparison. The rejection and group invalidation must be concurrency-safe and leave no partial side effects. Physical schema, transaction/lock ordering and runtime proof remain technical work.

**Acceptance command outcome:** Return a non-success conflict outcome; preserve the existing Active relationship; atomically invalidate all Pending invitations in the normalized-email group. No mapping/profile/relationship creation is permitted for the rejected acceptance.



## 14. CA-03/CA-04 authoritative transaction contract

The detailed implementation contract in **docs/coach-athlete-ca03-ca04-implementation-contract.md** is normative for invitation creation/acceptance ordering, Customer validation, Auth-user identity resolution, mapping reuse/reactivation, PD-UX-06/07 committed rejection outcomes, same-email competitor invalidation, idempotency and privacy-safe responses.

It supersedes earlier provisional wording in §§5.1–5.2 wherever inconsistent. In particular: Customer ownership/state is validated before AthleteProfile resolution; an Active relationship is checked only after resolving an Auth-linked AthleteProfile; PD-UX-07 rejection invalidates the entire same-normalized-email Pending group atomically; and all related writes/outbox/audit intent share one transaction. Use the global lock order and concurrency guarantees in the implementation contract. Exact RPC signatures and PostgreSQL lock implementation remain subject to CA-01/CA-02 validation.

## 23. CA-03/CA-04 RTI implementation contract reconciliation — 2026-12-18

This section supersedes earlier provisional CA-03/CA-04 wording in §§5, 19 and 20 where it states that invite-first identity binding, Customer locking, active-relationship conflict behavior, lock order or exact RPC contracts remain undefined.

Use **`docs/coach-athlete-ca03-ca04-implementation-contract.md`** for normative product lifecycle and **`docs/coach-athlete-ca03-ca04-rti-implementation-package.md`** for the physical implementation target and task-level handover.

The RTI package resolves the physical contract for:
- NOT NULL unique Auth-linked AthleteProfile and fail-closed Auth deletion;
- Pending invitation without Profile/Mapping FK;
- mapping history identity, archive/reactivation and cardinality;
- relationship composite integrity to the exact invitation and mapping Customer context;
- Customer row lock using immutable inviting Coach ID during acceptance;
- current verified Auth email source and exact `lower(btrim(email))` comparison;
- namespaced transaction advisory locks and deterministic command order;
- typed PD-UX-06/07/08 committed rejection outcomes, including `coach_blocked` same-email group invalidation;
- dedicated idempotency/audit/outbox tables and encrypted delivery-token handling;
- narrow RPC signatures, RLS/grants and function-owner security boundary.

The bounded slice includes the block table and Athlete block command required by PD-UX-08; unblock behavior remains outside MVP scope pending a separate product decision. Broader relationship revoke/freeze/archive behavior remains CA-08; in-app notification routing remains CA-09; email provider provisioning remains CA-26; deletion workflow remains D-05/CA-25. Email outbox intent is transactional; production provider delivery remains disabled until D-09 is satisfied.

**Readiness:** Backend integration contract for the bounded identity/mapping slice is prepared for Project Owner review. The owner must accept the physical choices in RTI package §13 before the slice is marked READY FOR IMPLEMENTATION. Runtime, Auth, Vault/pgcrypto, RLS/grants and independent-session concurrency proof remain mandatory before database-change acceptance/deployment. No implementation or runtime execution is claimed.
