# Coach–Athlete notification outbox

**Status:** acceptance producer stores one in-app intent; consumer and delivery remain **deferred to CA-09** and are **not implemented**.  
**Date:** 2026-12-28  
**Decision:** D-06 approved. R-71 routes invitation acceptance to the Coach in-app.

## Channel conventions

| Producer | Channel | Notes |
|---|---|---|
| `create_coach_athlete_invitation` and resend | `email` | Invitation delivery intent with an encrypted token. Unchanged by D-06. |
| `reject_coach_athlete_invitation` | `email` | Existing rejection intent. D-06 covers acceptance only; rejection routing was not changed. |
| `accept_coach_athlete_invitation` | `in_app` | D-06. Successful acceptance writes one `coach_athlete_invitation_accepted` intent in the same transaction. |

`public.notification_outbox.channel` is `text NOT NULL`. The tracked migration has no CHECK that enumerates channel values. On the disposable PostgreSQL 17.12 runtime, inserting `in_app` succeeds. The unique key is `(event_id, channel, resource_type, resource_id)`.

## Audit

| Component | Finding |
|---|---|
| `public.notification_outbox` | Created by `supabase/migrations/20261225140000_coach_athlete_transactional_support.sql`. Server-only: RLS enabled and forced, policy for `coach_athlete_owner`, no direct `anon` or `authenticated` access. |
| Producer | Acceptance keeps the existing transactional insert. Only the channel changed from `email` to `in_app`. Payload remains `{"relationship_id": ...}` with `resource_type='relationship'` and no ciphertext. Status stays `pending`, `attempt_count=0`. |
| Consumer / worker | None. Flutter, Edge Functions, CI and local configuration contain no consumer. No in-app notification table was added. |
| Template registry | None. `template_key` is stored text; no code resolves it to message content. |
| Delivery | Deferred to CA-09. No email and no in-app notification is sent by this change. |
| Retry and failure | Columns exist (`attempt_count`, `next_attempt_at`, lease fields, `last_error_code`). No worker uses them. |
| Deduplication | Unique `(event_id, channel, resource_type, resource_id)`. Idempotent acceptance replay returns the original result without creating another event. |
| Vault | Invitation tokens still use `coach_athlete_outbox_v1`. The acceptance intent stores no secret. |
| Local config and CI | The RTI-02 workflow runs `scripts/rti-02/outbox-integration.py`. |

## Delivery deferred

D-06 sets the stored acceptance channel. It does not implement delivery:

- no outbox consumer or worker;
- no `in_app_notifications` persistence model;
- no Coach inbox for these events;
- no retry, lease or post-revocation delivery policy.

Those remain CA-09. OUTBOX-02..OUTBOX-07 stay **Blocked**.

## Verification suites

`scripts/rti-02/outbox-integration.py` creates and accepts an invitation through the real RPCs on the loopback disposable database and removes its synthetic users afterwards. It sends no email and creates no in-app notification.

| Suite | Check | Current result |
|---|---|---|
| OUTBOX-01 | Acceptance creates exactly one `in_app` intent; original invitation token is cleared | Pass |
| OUTBOX-02 | Consumer recognizes the event | Blocked |
| OUTBOX-03 | Template is resolved | Blocked |
| OUTBOX-04 | Payload is validated | Blocked; stored payload shape and database rejection of a non-object payload are checked |
| OUTBOX-05 | Recipient is resolved under the existing security model | Blocked; relationship identifies the inviting Coach |
| OUTBOX-06 | Message is built without tokens or secrets | Blocked; stored intent is checked for token, email and ciphertext |
| OUTBOX-07 | Retry creates no duplicates; consumer failure is recoverable | Blocked; database uniqueness constraint is checked |
| OUTBOX-08 | Acceptance replay creates no second event and the intent stays `in_app` | Pass |

CI run [52323341376](https://github.com/edar-dev/powercoach-studio/actions/runs/52323341376) retained these results in artifact `18061128172`.

CA34-ACCEPTANCE and CA34-IDEMPOTENCY also assert that acceptance stores exactly one pending `in_app` intent and that replay does not add another.
