# Coach–Athlete CA-09 — In-App Notification Delivery Implementation Contract

**Status:** Consolidated discovery and implementation contract; implementation gated by the approved base dependency and remaining operational constants.
**Date:** 2026-12-28
**Repository:** edar-dev/powercoach-studio
**Normative baseline:** docs/coach-athlete-experience.md, especially R-70–R-75 and D-05/D-08/D-09.
**Related implementation:** PR #360 merged into `main` at `7b0e85a72651ca9db842a7d5dee78edb02602ee0`.
**Related security work:** PR #361 remains open/draft at `4d746c997361db3c95a3c8fe05d178108f1e616f`; its Critical RLS verification remains a separate gate.
**Mode:** Product/implementation contract. CA-09 implementation is tracked separately in PR #363. This document does not authorize hosted queries, production operations, deployment, or merge.

## Project Owner decisions incorporated

- DEC-CA09-01: invitation lifecycle scope.
- DEC-CA09-02: in-app routing only when a verified existing Auth identity can be associated; no AthleteProfile lookup by email.
- DEC-CA09-04/05: bounded retry and fixed-duration lease.
- DEC-CA09-06/10: dedicated worker identity.
- DEC-CA09-11: wait for PR #360 to merge before implementation.
- CA-31 Flutter inbox remains a separate slice.

These approvals do not imply numeric retry/lease values, hosted access, production deployment, or merge authorization.

---

## 1. Purpose and readiness boundary

CA-09 implements the server-side consumer and persistent in-app notification inbox for the **invitation lifecycle**. It consumes transactional outbox events created by successful business operations, resolves the correct recipient, validates the event, persists one visible notification, and provides recipient-scoped list/read/open operations.

CA-09 must preserve approved CA-03/CA-04 business behavior. Notification delivery must never repeat or reverse an invitation or relationship operation.

**Implementation base gate:** implementation must wait until PR #360 is merged and its outbox schema/producers are present on the selected base branch. Do not branch implementation from current main while it lacks the outbox producer. PR #361 is not the base dependency for CA-09.

**UI boundary:** Flutter notification/inbox presentation is CA-31 and remains separate. CA-09 provides backend contracts and test evidence only.

**Hosted boundary:** implementation verification is against the pinned disposable runtime. No hosted database query or mutation, deployment, or production worker activation is authorized by this contract.

## 2. Approved scope

### 2.1 In scope — invitation lifecycle

The CA-09 MVP must deliver the R-71 in-app events for:

| Event | Recipient | Producer state at discovery | CA-09 responsibility |
|---|---|---|---|
| Invitation created | Athlete, only when a verified existing Auth identity can be associated | Email outbox intent exists; no in-app intent | Add in-app intent under DEC-CA09-02 |
| Invitation accepted | Inviting Coach | In-app outbox intent exists | Consume and persist |
| Invitation rejected | Inviting Coach | Current producer writes an email-channel intent | Correct producer routing to in-app and consume |
| Invitation expired | Inviting Coach | No in-app intent; expiry is currently opportunistic | Add atomic expiry transition/event production and consume |
| Invitation revoked | Athlete, only when a verified existing Auth identity can be associated | No in-app intent; delivery ciphertext is cancelled | Add in-app intent and consume |

Publication/version, execution completion/correction, publication withdrawal, and relationship-revocation notifications are not part of this invitation-lifecycle MVP. They remain with their owning later slices. Relationship revocation depends on CA-08 and must not be simulated by invitation revocation.

No post-revocation notification may be sent to a former Coach, and no retroactive notification backfill is permitted (R-71).

### 2.2 Explicit exclusions

- Email delivery/provider integration (CA-26 / D-09).
- Push, digest, notification preferences.
- Flutter inbox UI, badge, localization and interaction (CA-31).
- Publication, execution, correction, withdrawal, or relationship-revocation event producers.
- Archive/delete notification UX in MVP.
- Hosted migration, production worker activation, deployment, or live data backfill.
- Any change to approved invitation acceptance, identity, mapping, idempotency, or relationship business semantics.

## 3. Normative traceability

| Requirement | CA-09 interpretation | Acceptance evidence |
|---|---|---|
| R-70 | Persistent in-app notification is required; push excluded. Invitation email remains a separate CA-26 channel. | Inbox row persists and is retrievable by recipient |
| R-71 | Invitation created/accepted/rejected/expired/revoked route to the specified party; no ex-Coach or retroactive delivery. | Event-to-recipient matrix tests |
| R-72 | Minimal payload; details only after authentication and fresh authorization; notification link is not a capability. | Payload privacy and open-time authorization tests |
| R-73 | Unread/Read state; read does not mutate business state; retry dedup; historical row may remain after access loss. | Read idempotency, dedup and stale-open tests |
| R-74 | No granular preferences, push or digest. | Scope/registry assertions |
| R-75 | Event only after successful operation; atomic business write + outbox intent; delivery failure does not repeat operation. | Transaction rollback and retry tests |
| NOT-001 | Invitation creation: email and in-app only if verified Auth identity is associable. | Producer + recipient association tests |
| NOT-002 | Email provider failure does not roll back invitation; email delivery is CA-26, not CA-09. | Explicitly deferred; no false Pass |
| NOT-003 | Former Coach receives no post-revocation execution notice. | Out of CA-09 invitation scope; dependency retained |
| NOT-004 / NOT-007 | Repeated delivery creates one visible notification per recipient/event. | Unique inbox key and replay tests |
| NOT-005 / NOT-008 / NOT-009 | Open rechecks current authorization; history can remain. | Open RPC tests; full relationship-revocation case depends on CA-08 |
| NOT-006 | Business rollback leaves no event/inbox row. | Transactional producer and consumer tests |
| OPS-001 | Expired lease can be reclaimed. | Independent-session lease tests |
| OPS-002 | At-least-once worker execution yields one visible side effect. | Concurrent/replay tests |
| OPS-005 | Stale lease token cannot acknowledge/retry after a newer claim. | Fencing-token test |
| OUTBOX-02 | Consumer recognizes supported event/channel. | Executable consumer test |
| OUTBOX-03 | Template/event type resolves through an allowlisted registry. | Template resolver tests |
| OUTBOX-04 | Payload validated against per-event schema. | Positive and malformed payload tests |
| OUTBOX-05 | Recipient resolved server-side from authoritative domain records. | Recipient isolation tests |
| OUTBOX-06 | Constructed message excludes secrets and unnecessary personal data. | Redacted payload assertions |
| OUTBOX-07 | Retry/recovery does not duplicate visible notifications. | Failure/retry tests |
| OUTBOX-08 | Producer replay remains idempotent. | Existing CA-03/CA-04 regression |

OUTBOX-02..07 must remain Blocked/Not Run until the corresponding consumer tests execute and retained evidence exists. They must never be marked Pass by registry configuration alone.

## 4. Verified starting implementation

The following findings were verified on PR #360 head 8bff341b563b473862716e33568c451a1ad30271 during discovery:

1. public.notification_outbox exists in the PR branch, not in current main.
2. Existing statuses are pending, claimed, sent, and cancelled; there is no failed status.
3. The outbox unique key is (event_id, channel, resource_type, resource_id).
4. The table has attempt_count, next_attempt_at, claimed_by, lease_token, lease_expires_at, sent_at, and last_error_code.
5. There is a pending/due partial index but no claimed-lease-expiry index.
6. RLS is enabled and forced; direct client access is revoked for anon and authenticated; the function-owner policy is for coach_athlete_owner.
7. The acceptance producer writes channel=in_app, template coach_athlete_invitation_accepted, payload {relationship_id}.
8. Invitation creation/resend currently write email intents; rejection currently writes an email intent; expiry and invitation revocation do not write in-app intents.
9. No outbox consumer, inbox table, template resolver, claim/ack/retry RPC, worker, or Coach–Athlete Flutter inbox exists.
10. Existing Flutter local notification services are OS reminders and are not an inbox implementation.

Implementation must revalidate these facts against the post-merge base before making physical changes. This document does not prescribe altering the current outbox schema unless a requirement below demands it.

## 5. Functional requirements

### CA09-FR-01 — Transactional event production

For every in-scope invitation lifecycle transition, write the corresponding outbox event in the same database transaction as the successful business-state transition. If the business operation rolls back, the outbox event must not exist.

### CA09-FR-02 — Event allowlist

The consumer processes only explicitly supported channel + template_key + resource_type combinations. Unknown channels, templates, resource types, or incompatible combinations fail closed and create no inbox row.

### CA09-FR-03 — Per-event payload validation

Validate payload shape and resource identity for each template. For acceptance, require the expected relationship_id and verify it matches resource_id. Do not trust payload identifiers without loading and validating the authoritative resource.

Unknown extra keys must be rejected for the MVP unless a later versioned event schema explicitly allows them. This is the fail-closed default.

### CA09-FR-04 — Server-side recipient resolution

Recipient identity must be derived from authoritative Auth/domain records, never from client input or a caller-supplied recipient.

- Created: resolve only an already-existing, verified Auth identity for the exact normalized invitation email, using a server-side mechanism. Do not query or match AthleteProfile by email. Do not reveal account existence to the inviting Coach. If no single verified Auth identity can be safely established, do not create an in-app event; email invitation behavior remains independent.
- Accepted: inviting Coach associated with the accepted relationship/invitation.
- Rejected: inviting Coach associated with the invitation.
- Expired: inviting Coach associated with the invitation.
- Revoked: Athlete only if an existing verified Auth identity can be associated under the same privacy rule as created.

The event must not be delivered to an identity inferred from an unverified email or from a mutable profile field.

### CA09-FR-05 — Minimal message construction

Use a versioned, allowlisted template registry. Store only the minimum fields needed to render a notification and navigate to a resource. Do not include invitation token, token hash, ciphertext, raw email, Customer id, personal workout data, sets, reps, loads, RPE, or notes.

The inbox row is a non-authoritative pointer to a resource. It is not an authorization grant.

### CA09-FR-06 — Persistent inbox

Persist exactly one logical notification for each (recipient_user_id, event_id). The inbox row contains recipient, event identity/type, template/version, resource reference, minimized presentation metadata, creation timestamp, and nullable read timestamp. Physical names and column types are implementation details subject to migration review.

### CA09-FR-07 — Idempotent delivery

Enforce a database uniqueness constraint on (recipient_user_id, event_id). Reprocessing an event must return the existing logical notification and must not create a second visible row.

### CA09-FR-08 — Lease claim and fencing

Claim work atomically. Each claim receives a fresh unguessable lease token and a fixed lease expiry. Acknowledge, retry, or terminal-fail operations must require the matching token and a still-valid lease. A stale worker must not mutate a row after a newer lease has been issued.

Expired claimed rows must be reclaimable. Claim selection must be concurrency-safe (e.g. FOR UPDATE SKIP LOCKED or equivalent). NULL next_attempt_at must be treated consistently as due for a newly pending event.

### CA09-FR-09 — Bounded retry and terminal outcome

Retry transient failures only up to a finite configured maximum, with bounded backoff and jitter. Permanent validation/unsupported-event failures must not retry indefinitely. Once the retry policy is exhausted, transition to a visible terminal failure state and retain a safe error category for operations.

Adding a failed status requires a migration and a matching constraint/test update. Do not represent terminal failure as cancelled, because cancellation means the business producer deliberately invalidated delivery.

**Numeric values are approved** as recorded in §12. They must be recorded as version-controlled configuration and tested at boundary values before implementation is considered complete.

### CA09-FR-10 — Recipient list and read

Authenticated recipients can list only their own notifications using stable keyset pagination ordered newest-first by (created_at DESC, id DESC). They can mark only their own notification Read. Mark-read is idempotent and changes only the notification read marker, never invitation/relationship state.

### CA09-FR-11 — Open-time authorization

Opening a notification re-runs current server-side authorization for the referenced resource. If access has been revoked or the resource is no longer available, return an authorization-safe result. The historical notification may remain according to R-73. Never rely on cached client state or notification identifiers as capabilities.

### CA09-FR-12 — Expiry production

Expiry must be a deterministic business transition, not merely a read-time side effect. A server-side scheduled expiry sweep (or an equivalent reliable domain operation) must transition due Pending invitations and create the Coach in-app outbox event atomically. The sweep must be idempotent and safe under concurrent execution.

### CA09-FR-13 — Cancellation race

If a pending/claimed event is cancelled by a legitimate business transition, the worker must not create a notification after cancellation. Acknowledge and insert operations must revalidate status and lease in the same transaction. A cancellation that wins the race must remain terminal.

### CA09-FR-14 — No client outbox writes

Clients cannot insert, update, claim, or delete outbox rows or inbox rows. Recipient-facing operations are narrow authenticated RPCs. Worker operations are callable only by the approved server-side worker path.

## 6. Non-functional and security requirements

1. Preserve RLS and least privilege. Do not grant direct outbox DML to anon or authenticated.
2. Create a dedicated NOLOGIN, NOBYPASSRLS worker function-owner role (proposed name: coach_athlete_worker). It receives only the minimum table/function privileges required by worker RPCs.
3. Server-side Edge Function authenticates using server-held credentials and invokes only narrow worker RPCs. The Supabase service_role key must never be present in Flutter or client bundles.
4. Do not grant broad direct service_role table DML as a substitute for worker RPCs. Inspect actual ACLs on the pinned runtime; explicitly assert the intended effective privileges. The server credential's ability to invoke the RPC must not imply direct table access.
5. Worker SECURITY DEFINER functions must have a dedicated owner, fixed safe search_path, fully qualified object references where practical, no PUBLIC EXECUTE, and no EXECUTE for anon/ordinary authenticated users.
6. Do not change grants on existing Coach–Athlete user RPCs to make worker calls succeed.
7. Inbox RLS must enforce recipient_user_id = auth.uid() for reads. Direct client writes are denied; mark-read uses a narrow function that changes only the caller's row and read marker.
8. Logs and metrics must exclude tokens, ciphertext, raw email, Auth user identifiers where unnecessary, and personal workout data. Use event UUID and safe error categories.
9. Delivery is at-least-once; visible inbox effect is effectively once through uniqueness and transactional upsert.
10. Worker network calls must not occur inside database transactions. CA-09 in-app persistence has no external provider call.
11. The worker must bound batch size, execution time, and lease duration. Exact values are operational parameters requiring approval.
12. All tests use synthetic users/data on the pinned disposable PostgreSQL/Supabase runtime. No hosted test or mutation.

## 7. Proposed data and API contracts

These are logical contracts, not approved physical names or executable SQL.

### 7.1 Inbox record

Minimum logical fields:

- id (stable notification identifier);
- recipient_user_id;
- event_id;
- event_type / template_key and template version;
- resource_type, resource_id;
- minimized presentation metadata (no secrets or unnecessary personal data);
- created_at;
- read_at nullable.

Required uniqueness: UNIQUE(recipient_user_id, event_id).

Retention remains governed by D-05. Do not add a TTL, scheduled purge, or deletion policy in CA-09.

### 7.2 Worker RPC responsibilities

Names below are illustrative and may change after schema review:

- claim_notification_outbox(limit, lease_duration): claims only due supported rows and returns row identifiers, payload, event metadata and lease token.
- ack_notification_outbox(id, lease_token): marks a successfully persisted event as sent only if the lease is current and valid.
- retry_notification_outbox(id, lease_token, safe_error_code, next_attempt_at): records a retryable failure and schedules the next attempt.
- fail_notification_outbox(id, lease_token, safe_error_code): records terminal failure after the bounded policy is exhausted.

Claim/ack/retry/fail must be transactionally safe and reject stale lease tokens. The worker cannot invoke invitation business RPCs.

### 7.3 Recipient RPC responsibilities

- list_my_in_app_notifications(cursor, page_size): recipient-only newest-first keyset pagination.
- mark_my_in_app_notification_read(notification_id): caller-owned row only; idempotent.
- open_my_in_app_notification(notification_id): fetches minimized target information only after re-running authorization.

Exact signatures, return types and error codes are implementation details. The behavior and security invariants above are normative.

## 8. Worker lifecycle

### 8.1 Outbox state model

    pending --claim--> claimed --successful inbox upsert + ack--> sent
    claimed --retryable failure within budget--> pending (attempt_count++, next_attempt_at)
    claimed --retry budget exhausted/permanent failure--> failed
    pending/claimed --business cancellation--> cancelled
    claimed --lease expiry--> reclaimable; next claim issues a new token
    stale lease token --ack/retry/fail--> rejected with no state change

The current schema does not include failed; implementing the terminal state requires an additive, reviewed migration and updated status constraint. Do not silently overload cancelled.

### 8.2 Processing sequence

1. Scheduled Edge Function starts with server-held credentials.
2. It calls the worker claim RPC; it does not read or update outbox tables directly.
3. For each claimed row, validate channel/template/resource combination.
4. Validate payload against the versioned event schema.
5. Load the authoritative invitation/relationship row and resolve the recipient server-side.
6. Re-check that the event is not cancelled and the lease is still current.
7. Build minimized presentation metadata.
8. Upsert the inbox row on (recipient_user_id, event_id).
9. Acknowledge the outbox row with the matching lease token.
10. On failure, call retry or terminal-fail RPC using safe error categories.
11. Leave email-channel rows to CA-26. CA-09 must not send email.

For in-app processing, inbox upsert and outbox acknowledgement should occur in one database transaction/RPC so a crash cannot leave an acknowledged event without a notification. If a separate two-step implementation is chosen, uniqueness and replay recovery must prove the same invariant.

### 8.3 Failure handling

| Failure | Required behavior |
|---|---|
| Worker crashes after claim | Lease expires; another worker can reclaim |
| Worker crashes after inbox upsert | Transaction rollback or idempotent replay; one visible row |
| Duplicate event delivery | Existing inbox row reused; no duplicate |
| Unknown template/channel | Fail closed; no inbox row; terminal classification |
| Invalid payload | No inbox row; safe error; bounded retry only if classified transient |
| Recipient cannot be resolved | No notification to guessed identity; terminal/skip classification must be deterministic and observable |
| Cancellation races with worker | Cancellation wins if committed before the transactional insert/ack guard; no later notification |
| Stale worker acknowledges | Fencing token rejects it |
| Auth identity is not verified/unique | No in-app notification; no account-existence disclosure to Coach |

## 9. Invitation event-to-recipient matrix

| Event | Required business transition | Recipient resolution | Required in-app event |
|---|---|---|---|
| Created | Invitation successfully created | Existing verified Auth identity for exact normalized recipient email, server-side only; no AthleteProfile lookup | Athlete, only if safely associated |
| Accepted | Invitation accepted and relationship activated | Coach from authoritative relationship/invitation | Coach |
| Rejected | Pending invitation rejected | Coach from authoritative invitation | Coach |
| Expired | Pending invitation transitions to Expired | Coach from authoritative invitation | Coach |
| Revoked | Pending invitation revoked by Coach | Verified associated Athlete identity if available | Athlete, only if safely associated |

No event is created for failed business operations. A notification is not sent to an ex-Coach after relationship revocation. Event creation and recipient selection must use authoritative state at the business transition, not a later mutable association.

## 10. User stories and acceptance criteria

### US-01 — Invitation lifecycle notice

As the intended party, I receive one persistent in-app notice when an in-scope invitation lifecycle event occurs and my Auth identity can be safely associated.

**Acceptance criteria**
- Each successful in-scope transition produces exactly one logical event per intended recipient.
- Created/revoked notifications are omitted when verified identity association cannot be established.
- No account-existence result is exposed to the inviting Coach.
- Reject, expire, and revoke route to the correct party.
- No email is sent by CA-09.

### US-02 — Duplicate delivery safety

As a recipient, I never see duplicate notifications because a worker retries or two workers overlap.

**Acceptance criteria**
- Replaying the same event yields one row for (recipient_user_id, event_id).
- Two independent workers cannot hold the same live lease.
- Stale lease token cannot ack, retry, or fail a row.

### US-03 — Crash recovery

As an operator, a crashed worker does not permanently strand claimed work.

**Acceptance criteria**
- Expired lease is reclaimable.
- New claim gets a different token.
- Old worker's token is rejected.
- Attempt count and next attempt follow the approved bounded policy.

### US-04 — Private inbox

As an authenticated recipient, I can list and mark read only my own notifications.

**Acceptance criteria**
- Cross-user list/read/open attempts return authorization-safe results.
- Direct table writes are denied.
- Mark-read changes only read_at.
- Keyset pagination has deterministic ordering and no duplicate/omitted rows under stable data.

### US-05 — Stale notification

As a user whose access has changed, opening an old notification does not restore access.

**Acceptance criteria**
- Opening re-runs current authorization.
- Notification ID is not a capability.
- Historical notification may remain.
- Full relationship-revocation regression requires CA-08 implementation and is not claimed complete before that dependency.

## 11. Test matrix and CI integration

| Test ID | Scenario | Evidence |
|---|---|---|
| CA09-T01 | Supported event/channel/template allowlist | Worker unit + disposable integration |
| CA09-T02 | Per-template payload validation, malformed and extra keys | Worker unit + DB integration |
| CA09-T03 | Recipient resolution for each lifecycle event | Disposable DB integration |
| CA09-T04 | Verified existing Auth association and no profile lookup | Privacy/security integration |
| CA09-T05 | Minimal payload excludes token/email/ciphertext/workout facts | Integration assertions |
| CA09-T06 | One inbox row per recipient/event under replay | DB unique constraint + integration |
| CA09-T07 | Claim concurrency with independent sessions | Two-session DB test |
| CA09-T08 | Lease expiry and reclaim | Two-session DB test |
| CA09-T09 | Stale ack/retry/fail rejected | Two-session fencing test |
| CA09-T10 | Bounded retry and terminal failure boundary | Unit + DB integration |
| CA09-T11 | Cancellation versus claimed worker race | Independent-session transaction test |
| CA09-T12 | Recipient-only list/read/open and RLS | pgTAP/RPC security tests |
| CA09-T13 | Mark-read does not mutate invitation/relationship | RPC integration |
| CA09-T14 | Expiry sweep is idempotent and emits one event | Concurrent DB integration |
| CA09-T15 | Rollback leaves no event/inbox row | Transaction atomicity |
| CA09-T16 | Registry cannot report OUTBOX-02..07 Pass without retained suite evidence | Registry negative-path tests |
| CA09-T17 | Existing CA34/FND regressions remain green | Existing mandatory suites |

CI plan:
- Extend the existing disposable database harness after PR #360 is merged.
- Add an explicit CA-09 suite registry with fail-closed missing/skipped/Not Run handling.
- Retain per-suite redacted evidence and machine-readable result files.
- Keep CA-31 Flutter UI tests out of CA-09 until that separate slice starts.
- Never mark OUTBOX-02..07 Pass without executed evidence.
- No hosted tests.

## 12. Remaining operational parameters and decisions

The Project Owner approved bounded retries, fixed-duration leases, and the numeric MVP baseline below on 2026-12-28. Runtime compatibility and boundary tests remain required.

| Parameter | Required decision | Current status |
|---|---|---|
| Maximum attempts | 5 total, including first claim | Approved |
| Backoff | Exponential, 30-second initial delay, 15-minute cap, bounded jitter within computed delay cap | Approved |
| Lease duration | Fixed 60 seconds | Approved |
| Batch size | 25 events | Approved |
| Worker execution timeout | 45 seconds, shorter than the 60-second lease | Approved |
| Scheduler cadence | Every minute; overlap-safe atomic claims | Approved |
| Permanent vs transient error taxonomy | Permanent: `unsupported_channel`, `unsupported_template`, `unsupported_resource_type`, `invalid_payload`, `resource_not_found`, `resource_state_mismatch`, `recipient_unresolved`; transient: `delivery_error`; exhausted crash budget: `attempts_exhausted` | Approved DEC-CA09-15 |
| Terminal state | Explicit `failed` state with `failed_at` and safe `last_error_code`; never overload `cancelled` | Approved and implemented in PR #363 |
| Redrive | No operator requeue in MVP; retain terminal evidence for diagnosis | Approved DEC-CA09-16 |

**Project Owner approved baseline (2026-12-28):**
- Maximum attempts: 5 total, including the first claim.
- Retry delay: exponential backoff with **full jitter**, `delay(n) = u × d(n)`, where `d(n) = min(15 minutes, 30 seconds × 2^(n-1))` and `u` is sampled uniformly from `[0, 1)`. The delay is therefore in `[0, d(n))` and never exceeds the approved cap. This replaces the equal-jitter interpretation in the initial PR #363 implementation and requires the migration and SQL boundary tests to use the same formula.
- Lease duration: fixed 60 seconds.
- Claim batch size: 25 events.
- Worker execution timeout: 45 seconds, shorter than the lease duration.
- Scheduler cadence: every minute; overlapping invocations are permitted only because atomic claim and lease fencing prevent duplicate ownership.

These values are approved as the CA-09 MVP operational baseline. Implementation must still validate compatibility with the selected Edge Function runtime and prove timing behavior in the disposable harness. Any change to these approved values requires a new Project Owner decision.

Other approved decisions:
- No notification archive/delete in MVP.
- Newest-first keyset ordering.
- Strict payload validation; reject unknown keys for the MVP.
- Server returns typed, privacy-safe error codes; user-facing localized copy belongs to CA-31.
- Retention remains governed by D-05; no TTL or purge is introduced.
- Email delivery remains CA-26; D-09 provider configuration remains outside CA-09.



### Project Owner decisions approved 2026-12-29

- **DEC-CA09-12 — terminal invitation cancellation:** cancel any undelivered `created` in-app event when its invitation becomes terminal. A cancellation that commits first prevents later delivery. Already delivered notifications remain historical records.
- **DEC-CA09-13 — Auth deletion boundary:** retain `ON DELETE RESTRICT` from inbox recipient to `auth.users`. Account deletion must not silently cascade or orphan notification records; a future account-deletion workflow must first apply the separately governed D-05 retention/deletion policy. This is a protective constraint, not approval of a retention duration or a deletion workflow.
- **DEC-CA09-14 — retry jitter:** use full jitter, uniformly sampled from zero up to the calculated exponential delay. The initial implementation's equal-jitter formula is not the approved behavior and must be corrected.
- **DEC-CA09-15 — error taxonomy:** approve the permanent, transient and exhausted-attempt codes in the table above. Error messages and payloads must not be logged.
- **DEC-CA09-16 — operator redrive:** no manual requeue operation in the MVP. Failed events remain terminal and diagnosable through retained safe status/error evidence; any future redrive requires a separately authorized operator workflow.

These decisions do not approve D-05 retention duration, account deletion implementation, hosted operations, production activation or deployment.

## 13. Implementation sequence after base gate

Implementation may start only after PR #360 is merged and the post-merge base SHA is verified, and after the numeric operational parameters in §12 are approved.

1. Revalidate outbox schema, producer behavior, grants and security helper contracts on the post-merge base.
2. Finalize numeric worker parameters and error taxonomy.
3. Add inbox schema, uniqueness, indexes, RLS and grants in an additive migration.
4. Add dedicated worker role and narrow SECURITY DEFINER claim/ack/retry/fail RPCs.
5. Add invitation lifecycle producer corrections: created, rejected, expired, revoked, preserving transaction atomicity and privacy rules.
6. Add scheduled expiry transition/sweep with independent-session idempotency tests.
7. Implement the server-side Edge Function worker; no direct table DML from the worker credential.
8. Add recipient list/read/open RPCs with fresh authorization checks.
9. Add consumer/template/payload/recipient tests and concurrency/failure tests.
10. Integrate OUTBOX-02..07 into the mandatory registry and retain evidence.
11. Run all relevant existing regression suites.
12. Hand off CA-31 separately for Flutter UI.

No implementation step authorizes hosted migration or production worker activation. Those require separate operational planning and explicit approval.

## 14. Risks and dependencies

| Risk/dependency | Consequence | Required control |
|---|---|---|
| PR #360 not merged | Current main has no outbox schema/producer | Wait for merge; verify resulting main SHA |
| Invitation-created account association | Account enumeration/privacy risk | Server-only verified Auth association; no profile lookup; no Coach-visible existence result |
| Reject producer currently uses email | Coach in-app requirement unmet | Correct producer to in_app atomically |
| Expiry currently opportunistic | Notification may never be emitted promptly | Scheduled, idempotent expiry transition |
| Invitation revoke has no in-app producer | Athlete notice missing | Add transactional producer with verified identity condition |
| Worker privilege too broad | Outbox/ciphertext exposure | Dedicated NOLOGIN role, narrow RPCs, ACL tests |
| Stale worker | Duplicate or incorrect status transition | Lease token fencing |
| Missing terminal state | Poison event may retry forever | Add explicit failed state and bounded retry |
| CA-08 absent | Full relationship-revocation stale-open proof incomplete | Keep dependency explicit; do not claim NOT-005 complete for that path |
| D-05 open | Retention period not approved | No TTL/purge in CA-09 |
| CA-31 separate | No user-facing Flutter inbox at CA-09 completion | Backend contract only; CA-31 owns presentation |

## 15. Explicit readiness verdict

**IMPLEMENTED IN PR #363 — READY FOR FINAL REVIEW, NOT YET MERGED.**

The base dependency is satisfied: PR #360 is merged at `7b0e85a72651ca9db842a7d5dee78edb02602ee0`. The CA-09 implementation is proposed in PR #363 and must be reviewed against this contract. The Project Owner approved the numerical worker baseline and DEC-CA09-12 through DEC-CA09-16 on 2026-12-29.

PR #363 reports disposable runtime verification for FND-01..04, CA34, CA09, OUTBOX-01..08 and GoTrue suites. Its current CI head and all subsequent corrective commits must be reverified before any merge decision. The full-jitter correction is a required implementation alignment.

CA-31, CA-26, CA-08 full revocation verification, D-05 retention approval, Critical RLS hosted remediation, hosted migration, production scheduler activation and deployment remain separate gates. This contract and PR #363 do not authorize any hosted or production operation.

---

## Appendix A — Discovery evidence references

Discovery inspected docs/coach-athlete-outbox.md and related contract files on PR #360. The consolidated discovery report recorded:
- PR #360 head 8bff341b563b473862716e33568c451a1ad30271;
- PR #361 head 4d746c997361db3c95a3c8fe05d178108f1e616f;
- current main at 5b29f6561f19f17d2e85380ae90cf524eb138f4f;
- exact-head RTI-02 and Flutter CI success for both PR heads at discovery time.

Before implementation, re-fetch PR state, workflow runs, and the merged #360 commit. Historical CI evidence must not be treated as evidence for a later head.
