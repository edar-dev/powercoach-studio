# Coach–Athlete — P3 Backend & Integration Design

**Status:** Design draft  
**Scope:** Server-side contracts and integration behavior only. No API, RPC, Edge Function, worker or provider implementation.

## 1. Purpose and boundaries

P3 translates the approved product behavior and P2 database/security design into implementation-neutral backend contracts. It specifies what each command/query must guarantee, not the exact deployed function signatures or framework.

The Flutter client is untrusted. It may request an operation but cannot establish actor identity, relationship membership, ownership, invitation validity or lifecycle permission. Server authorization is re-evaluated at operation time.

## 2. Domain command catalogue

| Domain | Command/query | Actor | Required behavior |
|---|---|---|---|
| Identity | Create/update explicit Customer→AthleteProfile mapping | Coach | Verify Customer is owned, type=Customer and not deleted; never infer from email |
| Invitations | Create invitation | Coach | Verify mapping, no self-relation, no active relationship, no block; seven-day expiry; idempotent |
| Invitations | List Coach invitations | Coach | Return only own invitations; never expose token |
| Invitations | List Athlete invitations | Authenticated Athlete | Return only invitations whose normalized recipient email matches verified Auth email |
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
One transaction validates actor, Customer ownership, mapping, no-self, block and Active relationship; expires stale Pending invitation for that Coach/mapping; inserts invitation, audit event and email outbox intent. Email delivery is asynchronous and must not be part of the transaction.

### Invitation acceptance
One transaction locks AthleteProfile coordination row before invitation row; revalidates Pending status, expiry, verified Auth email and no Active relationship; creates exactly one Active relationship; accepts the winning invitation; invalidates all other Pending invitations; records audit event. Any competing acceptance must fail safely without partial activation.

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
- First successful acceptance invalidates competing Pending invitations atomically.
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
| INT-03 | Media included in MVP and supported media types/size limits | Must match approved product scope; not assumed |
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
