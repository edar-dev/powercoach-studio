# Coach–Athlete notification outbox and in-app delivery

**Status:** CA-09 in-app delivery is implemented and verified on the disposable runtime. It is not deployed and no scheduler is active.  
**Contract:** `coach-athlete-ca09-implementation-contract.md` ([PR #362](https://github.com/edar-dev/powercoach-studio/pull/362)); R-70–R-75.  
**Migration:** `supabase/migrations/20261229120000_coach_athlete_in_app_notifications.sql`

Email delivery (CA-26), the Flutter inbox (CA-31), publication and execution notifications, and relationship-revocation notifications (CA-08) are not part of this slice.

## Producers

| Event | Channel | Template (version 1) | Recipient | Producer |
|---|---|---|---|---|
| Invitation created | `in_app` | `coach_athlete_invitation_created` | Verified existing Auth user of the invitation address | Trigger on `coach_athlete_invitations` |
| Invitation accepted | `in_app` | `coach_athlete_invitation_accepted` | Coach of the relationship | `accept_coach_athlete_invitation` |
| Invitation rejected | `in_app` | `coach_athlete_invitation_rejected` | Coach of the invitation | Trigger |
| Invitation expired | `in_app` | `coach_athlete_invitation_expired` | Coach of the invitation | Trigger, for all six commands that materialize expiry and for the sweep |
| Invitation revoked | `in_app` | `coach_athlete_invitation_revoked` | Verified existing Auth user of the invitation address | Trigger |
| Invitation created or resent | `email` | `coach_athlete_invitation` | Invitation address | `create_…`, `resend_…` (delivery is CA-26) |

- The trigger runs in the transaction of the state change, so the event and the transition commit or roll back together. Rejection no longer stores an email-channel intent.
- For created and revoked, exactly one verified, non-deleted Auth user must have the normalized address. Otherwise no event is stored. AthleteProfile is never queried. No RPC result, list or audit record shows the outcome to the Coach.
- `recipient_user_id` on the outbox row records the identity verified at the transition. Delivery resolves the address again and requires the same user, so a later owner of the address never receives the event.
- When an invitation becomes terminal, its undelivered "created" event is cancelled.
- A later account gets no retroactive notification.

## Delivery

`supabase/functions/notification-worker` runs one pass and returns counts:

1. `sweep_expired_coach_athlete_invitations()` expires due Pending invitations.
2. `claim_notification_outbox(worker_id, limit)` leases due events with `FOR UPDATE SKIP LOCKED`.
3. The worker validates each event against its registry, then calls `deliver_notification_outbox(id, lease_token)`.
4. A database or transport error calls `retry_notification_outbox`; an invalid event calls `fail_notification_outbox`.

`deliver_notification_outbox` is authoritative. In one transaction it locks the row, checks cancellation and the lease, repeats every validation, resolves the recipient, stores the inbox row and marks the event `sent`. There is no separate acknowledge RPC, so an event cannot be `sent` without a notification.

| State | Meaning |
|---|---|
| `pending` | Due when `next_attempt_at` is NULL or past |
| `claimed` | Leased; reclaimable after `lease_expires_at`, with a new token |
| `sent` | Notification stored |
| `cancelled` | A business transition invalidated delivery |
| `failed` | Terminal; `failed_at` and `last_error_code` are set. Never represented as `cancelled` |

### Operational baseline

Approved 2026-12-28. The database values are in `coach_athlete_notification_policy()`; the worker constants are in `_shared/notification_worker.ts` and a suite checks parity.

| Parameter | Value |
|---|---|
| Attempts | 5 in total. Every claim counts, including a claim whose worker crashed |
| Backoff | `d(n) = min(15 min, 30 s × 2^(n-1))` for failed attempt `n` |
| Jitter | `delay(n) = d(n)/2 + u × d(n)/2`, `u` uniform in `[0, 1)`; always between `d(n)/2` and `d(n)` |
| Lease | 60 seconds |
| Batch | 25 events per run; also the sweep limit |
| Worker timeout | 45 seconds |
| Cadence | Every minute; overlapping runs are safe |

With five attempts the scheduled delays are at most 30, 60, 120 and 240 seconds. The 15-minute cap is implemented and tested but is not reached at this attempt limit.

Supabase sets `statement_timeout = 8s` on the API login role, so one blocked database call ends after 8 seconds and is retried. Events that a run does not reach keep their lease and are reclaimed after it expires.

### Error codes

| Class | Codes |
|---|---|
| Permanent, no retry | `unsupported_channel`, `unsupported_template`, `unsupported_resource_type`, `invalid_payload`, `resource_not_found`, `resource_state_mismatch`, `recipient_unresolved` |
| Transient, retried | `delivery_error` |
| Budget used by crashed workers | `attempts_exhausted` |

Logs contain event UUIDs, counts and these codes or a SQLSTATE. There is no operator requeue in this slice.

## Recipient RPCs

| RPC | Behavior |
|---|---|
| `list_my_in_app_notifications(cursor_created_at, cursor_id, page_size)` | Own rows, `created_at DESC, id DESC`, page size 1–100 |
| `mark_my_in_app_notification_read(notification_id)` | Sets `read_at` once; idempotent |
| `open_my_in_app_notification(notification_id)` | Re-checks current access and returns `opened` with a minimal projection, or `resource_unavailable` |

An unknown id and another user's id both return `notification_unavailable`. The Coach opens an accepted notification only while the relationship is active. The athlete opens created and revoked notifications only while the current verified address matches the invitation. Copy and localization belong to CA-31.

## Security

| Role | Access |
|---|---|
| `coach_athlete_worker` (`NOLOGIN NOBYPASSRLS`) | Owns the worker RPCs. Outbox delivery-state columns without ciphertext and without email rows; inbox insert and deduplication columns. No access to invitations, relationships, profiles or Auth |
| `coach_athlete_owner` | Owns producers' helpers and recipient RPCs. Inbox RLS limits it to the current Auth subject; it can update only `read_at` |
| `service_role` | EXECUTE on the five worker RPCs. The default table privileges on `notification_outbox` were revoked; none on `in_app_notifications` |
| `anon`, `authenticated` | No table access. `authenticated` can execute only the three recipient RPCs |

The Edge Function requires the service-role credential itself; an anon or user JWT is refused. Inbox rows have no TTL, purge, archive or delete path (D-05). `recipient_user_id` references `auth.users` with `ON DELETE RESTRICT`, like the other Coach–Athlete tables, so a future account-deletion workflow must dispose of notifications first.

## Activation (not authorized)

Activation needs a separate decision. It requires the migration, the deployed function and a scheduler that calls the function every minute with the service-role credential from a server-side secret store. Events that are already pending are delivered by the first runs.

## Verification

`scripts/rti-02/run-ca09-suites.sh` and `scripts/rti-02/outbox-integration.py`; see `coach-athlete-rti-02-harness.md`. All suites use synthetic data on the loopback runtime.

| Suite | Scope |
|---|---|
| CA09-PRODUCER, CA09-DELIVERY, CA09-INBOX, CA09-SECURITY | pgTAP: producers, delivery, recipient RPCs, privileges |
| CA09-WORKER | Deno unit tests, type check and registry parity |
| CA09-CONCURRENCY | Independent PostgreSQL sessions |
| CA09-EDGE | The Edge Function through the local gateway, including the 45 s timeout and 60 s lease |
| OUTBOX-01..OUTBOX-08 | Acceptance event from producer to inbox through the Edge Function |

Not covered here: the relationship-revocation command (CA-08 does not exist; tests set the revoked state directly), hosted behavior and the production scheduler.
