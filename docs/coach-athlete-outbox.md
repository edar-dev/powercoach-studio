# Coach–Athlete notification outbox

**Status:** producer implemented; consumer and delivery **Blocked**.  
**Date:** 2026-12-28

## Audit

| Component | Finding |
|---|---|
| `public.notification_outbox` | Created by `supabase/migrations/20261225140000_coach_athlete_transactional_support.sql`. Server-only: RLS enabled and forced, policy for `coach_athlete_owner`, no direct `anon` or `authenticated` access. |
| Producer | `create_coach_athlete_invitation` and resend write `coach_athlete_invitation` with an encrypted invitation token. Rejection writes `coach_athlete_invitation_rejected`. Successful acceptance writes `coach_athlete_invitation_accepted` in the same transaction (`20261225170000_coach_athlete_acceptance_mapping_commands.sql`). |
| Acceptance intent | `channel='email'`, `resource_type='relationship'`, `resource_id` = relationship ID, payload `{"relationship_id": ...}`, no ciphertext, status `pending`, `attempt_count=0`. |
| Consumer / worker | None. Flutter, Edge Functions, CI and local configuration contain no consumer. The database has no outbox trigger or scheduled job that claims or sends rows. Lifecycle RPCs only cancel invitation-delivery intents and clear their ciphertext. |
| Template registry | None. `template_key` is stored text; no code resolves it to message content. |
| Email dispatch | None for this outbox. The local Mailpit sink used by the GoTrue tests captures only Supabase Auth verification email. |
| Retry and failure | The table has `attempt_count`, `next_attempt_at`, `claimed_by`, `lease_token`, `lease_expires_at` and `last_error_code`. Allowed statuses are `pending`, `claimed`, `sent`, `cancelled`. No worker uses the claim or retry fields. |
| Deduplication | Unique `(event_id, channel, resource_type, resource_id)`. Idempotent acceptance replay returns the original result without creating another event. |
| Vault | `coach_athlete_encrypt_delivery_secret(text)` reads `coach_athlete_outbox_v1` from `vault.decrypted_secrets` and encrypts with AES-256. A missing secret raises `dependency_unavailable` (55000). The harness provisions a synthetic secret after replay. The acceptance intent does not store a secret. |
| Local config and CI | `supabase/config.toml` defines no outbox worker. `.github/workflows/rti-02-database-harness.yml` runs `scripts/rti-02/outbox-integration.py` through the RTI-02 harness. |

The acceptance event therefore exists only as a database row. A deployed external worker cannot be ruled out from the repository; none is documented for this event.

## Why no consumer was added

R-71 in `coach-athlete-experience.md` routes invitation accepted, rejected and expired to the **Coach in-app**. The stored acceptance intent uses `channel='email'`, the same shape as the rejection intent. The RTI implementation package excludes in-app notification routing (CA-09) and leaves email provider and retry policy to D-09/CA-26. There is no in-app notification table or template registry.

The recipient is defined: the inviting Coach, identified by `coach_athlete_relationships.coach_user_id`. The delivery channel and storage are not reconciled. Implementing an email consumer would contradict R-71; implementing an in-app consumer would add a new persistence and routing model. The Product Owner must decide:

1. whether acceptance intents should remain `email` or be changed to an in-app channel, including handling of existing pending rows;
2. where persistent in-app notifications are stored and how the Coach reads them (CA-09);
3. retry limits, lease duration and behavior when the relationship has been revoked before delivery (R-71: no post-revocation notification to an ex-coach).

## Verification suites

`scripts/rti-02/outbox-integration.py` creates and accepts an invitation through the real RPCs on the loopback disposable database and removes its synthetic users afterwards. It sends no email.

| Suite | Check | Current result |
|---|---|---|
| OUTBOX-01 | Acceptance creates exactly one intent; original invitation token is cleared | Pass |
| OUTBOX-02 | Consumer recognizes the event | Blocked |
| OUTBOX-03 | Template is resolved | Blocked |
| OUTBOX-04 | Payload is validated | Blocked; stored payload shape and database rejection of a non-object payload are checked |
| OUTBOX-05 | Recipient is resolved under the existing security model | Blocked; relationship identifies the inviting Coach |
| OUTBOX-06 | Message is built without tokens or secrets | Blocked; stored intent is checked for token, email and ciphertext |
| OUTBOX-07 | Retry creates no duplicates; consumer failure is recoverable | Blocked; database uniqueness constraint is checked |
| OUTBOX-08 | Acceptance replay creates no second event | Pass |

OUTBOX-07 covers both retry and failure recovery, so the eight registry IDs cover the nine requested end-to-end points. A test-only adapter is not used as a substitute for a product consumer. Once the decisions above are made, replace the blocked consumer checks with execution of the real consumer against a local sink.
