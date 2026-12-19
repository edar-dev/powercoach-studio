# Coach–Athlete — CA-03/CA-04 RTI Implementation Package

**Status:** READY FOR IMPLEMENTATION — bounded CA-03/CA-04 identity and mapping foundation; NOT READY FOR MIGRATION or RELEASE  
**Date:** 2026-12-18  
**Scope:** Bounded identity, invite-first Customer mapping and invitation acceptance foundation  
**Normative product sources:** `coach-athlete-experience.md` BASE-001–BASE-110 and PD-UX-01–PD-UX-08  
**Normative lifecycle contract:** `coach-athlete-ca03-ca04-implementation-contract.md`  
**Physical design companion:** `coach-athlete-ca03-ca04-physical-design-proposal.md`  
**Mode:** Implementation handover. The approved bounded-slice status authorizes starting with RTI-01 read-only repository preflight. Execute subsequent RTI tasks only when explicitly selected by the Project Owner. This package does not authorize hosted/production migrations, remote Supabase mutation or deployment; executable database changes remain gated by CA-02 evidence and explicit authorization.

## 1. Purpose and readiness boundary

This package converts the approved CA-03/CA-04 logical contract into a bounded implementation handover. It resolves the physical-design choices that can be determined from the approved product baseline and current repository/remote inventory. Runtime-dependent behavior remains an explicit implementation verification gate; it is not represented as passed.

The bounded identity/mapping foundation is **READY FOR IMPLEMENTATION** following the completed Project Owner self-review and task estimation recorded in §13. It is not READY FOR MIGRATION or READY FOR RELEASE.

### 1.1 Included

- Auth-linked AthleteProfile identity shell.
- Immutable Coach + Customer identity context on Pending invitations.
- Coach-owned Customer validation against `public.coach_entities`.
- Invitation create, list, inbox, resend, revoke and reject commands.
- Verified invitation acceptance, profile resolution/creation, mapping create/reuse/reactivation and relationship activation in one transaction.
- Mapping archive/reactivation commands and cardinality.
- Athlete/Coach block history and enforcement at invitation creation when identity is already mapped, and at verified acceptance after Auth-linked profile resolution (PD-UX-08).
- Idempotency receipts, minimal audit events and encrypted invitation-delivery outbox intent.
- RLS, grants, narrow RPC boundary and verification contract.

### 1.2 Explicitly excluded

- AthleteProfile personal fields, CoachProfile, preferences and profile disclosure.
- Relationship revocation/freeze/archive and downstream execution effects (CA-08). Block persistence and checks required by PD-UX-08 are included in this slice; broader relationship revocation/freeze remains deferred.
- Publication, execution, goals, measurements, statistics, calendar, media, export and deletion workflows.
- Email-provider selection/provisioning and production delivery activation (D-09 / CA-26).
- In-app notification routing beyond the business-event/outbox contract (CA-09).
- Any read/write, migration, consolidation or ACL/RLS change to the normalized legacy Coach tables.
- Remediation of the three pre-existing Critical RLS findings; that remains a separate security work package.
- Repair or replay of the accepted `access_waitlist` historical migration exception.

### 1.3 Gate separation

| Gate | Required before | Status / treatment |
|---|---|---|
| Product and logical contract | Implementation | Complete; PD-UX-01–08 and CA-03/CA-04 contract are normative |
| CA-01 bounded inventory | Physical planning | Complete for the bounded source and accepted waitlist exception; exact migration-ledger parity is not claimed |
| CA-01 normalized-table provenance | Any work touching normalized legacy tables | Open, explicitly outside this slice |
| CA-02 disposable runtime | Accepting executable DDL/RPC/RLS or deploying DB changes | Not run; implement a GitHub Actions local-only stack and retain evidence |
| PD-UX-08 block enforcement | Enabling invitation create/accept | Decision adopted. Implement block history/checks in this slice; mapped targets are blocked at creation, unmapped targets are checked after Auth-linked profile resolution at acceptance |
| Supabase Auth email semantics | Enabling acceptance | Runtime proof required before enabling acceptance |
| D-05 | Account deletion/retention-sensitive behavior | External gate; account deletion is not implemented in this slice |
| D-09 | Production invitation email | External provider/configuration gate; outbox may be exercised with a local test adapter |
| D-07 / D-10 | Production operations and rollout | External operational gates, not blockers to this isolated implementation slice |

## 2. Authoritative product invariants

1. Coach starts from a Customer currently owned by that Coach. A Customer is not an Athlete identity.
2. Coach cannot browse, search, select, claim, create or merge AthleteProfiles.
3. A Pending invitation exists without AthleteProfile or mapping references.
4. Pending invitation stores immutable `coach_user_id`, `customer_id`, delivery recipient and normalized recipient.
5. Email comparison is exactly `lower(trim(email))`; no plus-tag, dot or provider-specific alias folding.
6. Email is only a Pending-invitation correlation key. Auth user ID is the permanent identity anchor after acceptance.
7. Acceptance requires a currently verified Auth email matching the invitation's immutable normalized recipient.
8. Customer existence, type, owner, non-deleted state and non-archived state are checked before AthleteProfile lookup or creation.
9. Customer unavailable, soft-deleted, archived, wrong-type or no longer Coach-owned invalidates the same-email Pending group and creates no profile, mapping or relationship side effect (PD-UX-06).
10. A resolved Athlete with an Active relationship causes rejection and invalidation of the same-email Pending group; existing relationship remains unchanged (PD-UX-07).
11. Profile resolution is only by authenticated Auth user ID. Never match an unlinked profile by email, name or phone.
12. A successful acceptance creates/reuses exactly one Auth-linked AthleteProfile, creates/reuses/reactivates the exact mapping and creates one Active relationship atomically.
13. First successful acceptance wins across the same normalized-email Pending group. Different addresses are not presumed to identify the same person.
14. At most one non-archived mapping exists per Coach/AthleteProfile; at most one Active relationship exists per AthleteProfile across all Coaches.
15. Mapping history is stable: same Coach/Customer cannot silently be rebound to a different AthleteProfile.
16. Self-invitation is rejected when the authenticated accepting Auth user is the inviting Coach; no self-relationship can be created.
17. A block prevents a new relationship but does not revoke an existing relationship. If an exact Coach/Customer mapping identifies the target Athlete, invitation creation checks the block and rejects generically. If no mapping exists, do not look up a profile by email; allow the Pending invitation. Acceptance checks the block after Auth-linked profile resolution and, if blocked, invalidates the same-email Pending group with reason `coach_blocked` and creates no mapping/relationship (PD-UX-08).
18. Every mutation is server-authorized, idempotent and transactionally atomic. Client-supplied actor IDs and ownership claims are ignored.

## 3. Physical persistence contract

The following is the implementation target. Exact SQL identifiers may follow repository naming conventions, but must preserve these keys and invariants.

### 3.1 `athlete_profiles`

| Column | Type | Nullability / rule |
|---|---|---|
| `id` | uuid | PK, generated server-side |
| `user_id` | uuid | NOT NULL, UNIQUE, FK to `auth.users(id)` ON DELETE RESTRICT |
| `created_at` | timestamptz | NOT NULL, server-generated |
| `updated_at` | timestamptz | NOT NULL, server-maintained |

No nullable/unlinked profile is created by this slice. No personal attributes or email/name/phone fields are included. Historical unlinked profiles, if later discovered, are not imported, exposed, claimed or merged by this slice.

**Auth deletion disposition:** use `ON DELETE RESTRICT` for the identity link. The slice does not implement Auth-account deletion or automatic unlinking. This fail-closed choice prevents silent profile unlinking or history cascade. A future D-05-approved deletion workflow must explicitly dispose of dependent records before Auth deletion. Auth deletion/recreation never triggers email-based relinking.

### 3.2 `coach_customer_athlete_mappings`

| Column | Type | Nullability / rule |
|---|---|---|
| `id` | uuid | PK, generated |
| `coach_user_id` | uuid | NOT NULL, Auth FK ON DELETE RESTRICT |
| `customer_id` | text | NOT NULL, immutable reference to `coach_entities.id` |
| `athlete_profile_id` | uuid | NOT NULL, FK to `athlete_profiles.id` ON DELETE RESTRICT |
| `created_at` | timestamptz | NOT NULL |
| `archived_at` | timestamptz | NULL means non-archived |
| `archived_by` | uuid | NULL until archive; server-derived actor ID, no cascading FK |

Required constraints:
- PK `id`.
- UNIQUE `(coach_user_id, customer_id)` across all history.
- UNIQUE composite target `(id, coach_user_id, customer_id, athlete_profile_id)` for relationship integrity.
- Partial UNIQUE `(coach_user_id, athlete_profile_id) WHERE archived_at IS NULL`.
- No FK to `coach_entities`: its Customer identity is a composite owner/type/text key, and the accepted invitation must survive Customer hard deletion.
- Immutable association columns. Archive/reactivation changes only lifecycle metadata.

Lifecycle:
- Exact active tuple: reuse same mapping ID.
- Exact archived tuple: reactivate same mapping ID after Customer and uniqueness checks.
- Same Coach/Customer mapped to a different Athlete: fail closed; never reassign.
- Same Coach/Athlete already has a non-archived mapping to another Customer: fail closed.
- Mapping cannot be archived while an Active relationship references it; relationship revocation is a separate operation and must happen first.
- Archive does not revoke a relationship or delete history.
- Reactivation requires the Customer to exist, be a Customer, remain owned by the Coach and be non-deleted; it also requires no conflicting non-archived mapping.

### 3.3 `coach_athlete_invitations`

| Column | Type | Nullability / rule |
|---|---|---|
| `id` | uuid | PK, generated |
| `coach_user_id` | uuid | NOT NULL, Auth FK ON DELETE RESTRICT |
| `customer_id` | text | NOT NULL, immutable; no Customer FK |
| `recipient_email` | text | NOT NULL, immutable |
| `recipient_email_normalized` | text | NOT NULL, generated as `lower(btrim(recipient_email))` |
| `token_hash` | bytea | NOT NULL, UNIQUE, exactly 32 bytes (SHA-256) |
| `status` | text | NOT NULL; lowercase values listed below |
| `message` | text | NULL; maximum 4,000 characters, subject to existing input validation |
| `created_at` | timestamptz | NOT NULL, server-generated |
| `expires_at` | timestamptz | NOT NULL, exactly seven days after creation; CHECK equals `created_at + interval '7 days'` |
| `responded_at` | timestamptz | NULL except Accepted/Rejected |
| `revoked_at` | timestamptz | NULL except Revoked |
| `expired_at` | timestamptz | NULL except Expired |
| `invalidated_at` | timestamptz | NULL except Invalidated |
| `invalidated_reason` | text | NULL except Invalidated; allowlisted code |

Status values: `pending`, `accepted`, `rejected`, `revoked`, `expired`, `invalidated`.

Required constraints/indexes:
- UNIQUE `token_hash`; CHECK `octet_length(token_hash) = 32`.
- UNIQUE composite target `(id, coach_user_id, customer_id)`.
- Partial UNIQUE `(coach_user_id, customer_id) WHERE status = 'pending'`.
- Index `(recipient_email_normalized, status, expires_at, id)`.
- CHECK `expires_at = created_at + interval '7 days'`.
- State/timestamp CHECK implements §4.
- No `athlete_profile_id`, no `mapping_id`, no FK to either.
- No FK to Customer; Customer ID remains immutable after hard deletion.
- Recipient, normalized recipient, Coach, Customer, token hash, creation and expiry fields cannot be updated by any command.

### 3.4 `coach_athlete_relationships`

| Column | Type | Nullability / rule |
|---|---|---|
| `id` | uuid | PK |
| `coach_user_id` | uuid | NOT NULL, Auth FK ON DELETE RESTRICT |
| `customer_id` | text | NOT NULL, immutable Customer context |
| `athlete_profile_id` | uuid | NOT NULL, FK to AthleteProfile ON DELETE RESTRICT |
| `mapping_id` | uuid | NOT NULL |
| `invitation_id` | uuid | NOT NULL, UNIQUE |
| `status` | text | NOT NULL: `active` or `revoked` |
| `activated_at` | timestamptz | NOT NULL |
| `revoked_at` | timestamptz | NULL iff Active |
| `revoked_by` | uuid | NULL iff Active; server-derived |
| `created_at` | timestamptz | NOT NULL |

Required integrity:
- FK `(mapping_id, coach_user_id, customer_id, athlete_profile_id)` to the mapping composite target.
- FK `(invitation_id, coach_user_id, customer_id)` to the invitation composite target.
- UNIQUE `invitation_id`.
- Partial UNIQUE `athlete_profile_id WHERE status = 'active'`.
- CHECK Active has no revoked metadata; Revoked has both `revoked_at` and `revoked_by`.
- Relationship FK structure proves that the accepted invitation and mapping refer to the same Coach and Customer; the RPC additionally proves the mapping's AthleteProfile is the authenticated user's linked profile.
- Revoked is terminal; a later relationship is a new row from a new invitation.

### 3.5 Supporting transactional tables

Use dedicated Coach–Athlete tables. Do not reuse the existing remote `public.audit_events` or `public.idempotency_records` because their RLS/grant findings and external consumers are not resolved.


**`athlete_coach_blocks`** (block foundation included; relationship revocation remains CA-08)
- `id uuid PK`, `athlete_profile_id uuid NOT NULL FK athlete_profiles ON DELETE RESTRICT`, `coach_user_id uuid NOT NULL FK auth.users ON DELETE RESTRICT`, `created_at timestamptz NOT NULL`, `removed_at timestamptz NULL` (reserved for a future approved unblock lifecycle; MUST remain NULL in this slice).
- Partial UNIQUE `(athlete_profile_id, coach_user_id) WHERE removed_at IS NULL`; this slice creates one active block row and never sets `removed_at`.
- Block is Athlete-controlled through `block_coach(invitation_id, idempotency_key)`. It requires an existing AthleteProfile linked to `auth.uid()` and derives the Coach from the immutable invitation after verifying the current confirmed Auth email; it never creates a profile. No client-supplied actor, profile or Coach ID is trusted. No unblock command or UI is included because unblock behavior is not defined by the approved MVP baseline; `removed_at` remains NULL.
- A block does not revoke an existing relationship. It prevents a new relationship. Direct client table access is denied; block existence and history remain server-only. No block-list projection is included in this slice.

**`coach_athlete_audit_events`**
- `id uuid PK`, `event_id uuid UNIQUE NOT NULL`, `actor_user_id uuid NULL`, `event_type text NOT NULL`, `resource_type text NOT NULL`, `resource_id uuid NULL`, `outcome text NOT NULL`, `metadata jsonb NOT NULL DEFAULT '{}'`, `created_at timestamptz NOT NULL`.
- Append-only. Metadata is allowlisted and non-sensitive. No invitation token, email address, Customer payload, personal notes or raw error text.
- Actor/resource IDs are retained as opaque identifiers without cascading FKs.

**`operation_idempotency`**
- PK `(actor_user_id, operation, idempotency_key)`.
- Store SHA-256 `request_hash`, stable `result_code`, optional `resource_id`, `created_at`, `completed_at`.
- Do not persist raw token or arbitrary response payload.
- Same key + same hash returns the same logical outcome. Same key + different hash returns `idempotency_conflict`.
- A replay containing a resource ID reauthorizes and reconstructs the current minimal projection. It never replays stale protected data.
- No receipt-retention duration is invented; cleanup is disabled until D-05/privacy retention policy is approved.

**`notification_outbox`**
- Store `id`, `event_id`, `channel`, `resource_type`, `resource_id`, `template_key`, non-sensitive `payload jsonb`, `secret_payload_ciphertext bytea`, `secret_key_version`, `status`, `attempt_count`, `next_attempt_at`, `claimed_by`, `lease_token`, `lease_expires_at`, `created_at`, `sent_at`, `last_error_code`.
- Unique `(event_id, channel, resource_type, resource_id)`. Do not duplicate recipient email in the outbox; the trusted worker resolves it from the referenced invitation immediately before delivery.
- Invitation token is random and high entropy; store only SHA-256 in the invitation row. The delivery token is stored only as integrity-protected encrypted ciphertext in the server-only outbox, never plaintext. Use a Vault-managed secret and `pgcrypto` PGP symmetric encryption with AES-256; persist a key-version identifier. Decrypt only in the trusted delivery worker. Before delivery, re-read the referenced invitation and require it is still Pending and unexpired; resolve the recipient from that invitation, not from a duplicated outbox email. Clear ciphertext when the invitation becomes terminal or expires. Retain the active key version while any Pending invitation depends on it.
- This is the technical mechanism that preserves same-token resend without persisting a plaintext token. It requires local-runtime verification of Vault/pgcrypto behavior and a production secret provisioned separately; no production secret is created by this preparation work.
- Email provider, sender, domain, retry policy and production activation remain D-09/CA-26 gates. No email provider call occurs inside a database transaction.

## 4. Invitation state/timestamp truth table

The database uses lowercase status values. Exactly one terminal timestamp is permitted for terminal states.

| Status | Required | Must be NULL |
|---|---|---|
| `pending` | none | responded_at, revoked_at, expired_at, invalidated_at, invalidated_reason |
| `accepted` | responded_at | revoked_at, expired_at, invalidated_at, invalidated_reason |
| `rejected` | responded_at | revoked_at, expired_at, invalidated_at, invalidated_reason |
| `revoked` | revoked_at | responded_at, expired_at, invalidated_at, invalidated_reason |
| `expired` | expired_at | responded_at, revoked_at, invalidated_at, invalidated_reason |
| `invalidated` | invalidated_at and allowlisted invalidated_reason | responded_at, revoked_at, expired_at |

Allowed invalidation reasons: `customer_unavailable`, `active_relationship_exists`, `coach_blocked`. The latter is authorized by PD-UX-08.

CHECK constraints enforce row-state consistency. RPCs enforce legal transitions and immutable columns. No client table DML is granted.

## 5. Customer concurrency and deletion contract

Customer key in the current repository/remote model is `(user_id, type, id)`; Customer is `type = 'customer'`, `deleted = false`. There is no FK from invitations/mappings to this JSONB-backed row. Product eligibility additionally requires the Customer not to be archived. RTI-01 confirmed the `deleted` tombstone but did not establish the authoritative persisted source or representation of `isArchived`; this must be verified before implementing the eligibility check. Do not infer `isArchived = false` from a missing/unmapped field.

Every invitation create/accept and mapping-reactivation command validates the Customer in the same transaction. Mapping archival is a lifecycle-only operation and must remain possible even if the historical Customer row is missing, deleted or archived:
1. Acquire the required email/Auth coordination locks first, following §6.
2. Lock the exact `coach_entities` Customer row with `SELECT ... FOR UPDATE` using the immutable inviting Coach ID from the invitation, `user_id = invitation.coach_user_id`, `type = 'customer'`, `id = invitation.customer_id`. For invitation creation/reactivation, the Coach ID is derived from `auth.uid()`; for acceptance/rejection, it is read from the locked invitation and is not the accepting Athlete's Auth ID. Mapping archival is excluded from this Customer-row lock and eligibility check.
3. Re-read `user_id`, `type`, `id`, `deleted` and the authoritative archived state after the lock.
4. If missing, wrong type, soft-deleted, archived or no longer Coach-owned, return the approved typed outcome; acceptance invalidates the same-email Pending group with `customer_unavailable` and no identity side effects.
5. Mapping reactivation requires the same current Customer eligibility. Mapping archival does not require a current Customer row.

The existing owner hard DELETE and soft-delete UPDATE acquire a row lock on the same row. If deletion or ownership transfer commits first, acceptance finds no row under the invitation's immutable Coach ID and invalidates. If acceptance locks first, deletion/transfer waits until acceptance commits; the acceptance is ordered before the later mutation. This serializes the race without adding a Customer FK or changing `coach_entities` grants/RLS.

**Non-interference:** do not change the existing Customer delete implementation, table, policies, grants or JSONB payload in this slice. A post-acceptance Customer deletion does not cascade or rewrite mapping/relationship history. Any future policy that archives a mapping or revokes a relationship on Customer deletion is a separate product decision and is not inferred here.

## 6. Locking, transaction and idempotency contract

### 6.1 Coordination key derivation

Use PostgreSQL transaction-scoped advisory locks. Derive a signed 64-bit key with the built-in `pg_catalog.hashtextextended(namespace || ':' || canonical_value, 0)`. Namespaces are fixed literals:
- `coach-athlete:recipient-email` + normalized email;
- `coach-athlete:auth-user` + canonical Auth UUID.

Hash collisions can only serialize unrelated operations; they cannot permit two identical canonical keys to bypass the same lock. Locks are transaction-scoped and require no cleanup.

### 6.2 Global order

Every mutation follows this order; omit resource classes not used by that command. The block-pair key is exactly `pg_catalog.hashtextextended('coach-athlete:block:' || athlete_profile_id::text || ':' || coach_user_id::text, 0)` and is acquired with `pg_advisory_xact_lock`. All commands use this exact namespace, field order and seed; hash collisions may only over-serialize.
1. Normalized recipient-email advisory lock.
2. Auth-user advisory lock.
3. Customer row lock(s), stable key order.
4. Invitation row locks, ascending invitation UUID.
5. AthleteProfile row.
6. Mapping row locks, stable tuple/UUID order.
7. Namespaced block-pair advisory lock, where applicable, derived from the stable `(athlete_profile_id, coach_user_id)` pair.
8. Block row/check or write.
9. Relationship row/check and insert.
10. Idempotency receipt completion, audit append and outbox intent.

The idempotency unique-key claim is made only after coordination locks and before business writes. No command may acquire a later resource class and then request an earlier class. Re-read mutable state after locks. Use one database transaction per business command.

### 6.3 Command-specific order

- **Create invitation:** recipient-email lock → Auth-user lock for Coach actor → Customer row lock → existing Pending invitation rows → read exact mapping locator; if present lock its AthleteProfile then mapping → acquire the block-pair advisory lock and check active block → check existing Active relationship → idempotency receipt → invitation/audit/outbox writes. If no mapping exists, do not resolve the recipient by email and proceed without a block lookup.
- **Accept invitation:** read invitation only as an untrusted locator → recipient-email lock → Auth-user lock for accepting Athlete → inviting Coach's Customer row lock → all same-email Pending invitation rows in UUID order → current Auth email/verification check → idempotency receipt claim → AthleteProfile row or insert → exact mapping locator/row lock if present → acquire the block-pair advisory lock and check active block → if blocked invalidate same-email group with `coach_blocked`; otherwise resolve/create/reactivate mapping → Active relationship check/insert → invitation transitions, audit/outbox writes and receipt completion.
- **Reject/revoke/resend invitation:** untrusted locator → recipient-email lock → Auth-user lock for actor → invitation rows → idempotency receipt claim → transition or delivery-intent write, audit and receipt completion. These commands do not require a Customer row to remain present.
- **Archive mapping:** Auth-user lock for Coach → read mapping locator → AthleteProfile row → mapping row → prove no Active relationship references it → idempotency receipt claim → archive/audit. Archival remains possible if the historical Customer row has already been deleted.
- **Reactivate mapping:** Auth-user lock for Coach → Customer row lock → AthleteProfile row → mapping row → prove exact tuple and no conflicting non-archived mapping → idempotency receipt claim → reactivate/audit. A block prevents relationship establishment, not maintenance of an existing identity mapping.
- **Block Coach from Pending invitation:** read the invitation locator without locking to derive recipient-email and Coach keys → recipient-email advisory lock → Auth-user lock for Athlete → lock all Pending invitations for the same normalized recipient email in UUID order → verify current Auth email is confirmed and matches the invitation → require an existing AthleteProfile linked to `auth.uid()` (do not create one) → acquire the same namespaced block-pair advisory lock → re-read/validate invitation and ownership → claim idempotency receipt → insert a new active block history row → invalidate Pending invitations for the same Coach and normalized recipient email with `coach_blocked`, clearing delivery ciphertext → complete receipt/audit. Other Coaches' invitations are not invalidated. Acceptance and mapped invitation creation use the same pair lock, preventing absent-row races.

### 6.4 Transaction outcomes

- Success commits profile, mapping, relationship, invitation group transitions, idempotency receipt, audit and outbox intent together.
- PD-UX-06/07/08 outcomes intentionally commit invalidation and a minimal idempotency/audit receipt before returning a typed non-success result.
- Expiry materialization commits `expired` before returning `invitation_expired`.
- Mapping/customer conflict and unexpected database errors roll back all writes.
- External email provider calls are never made while transaction locks are held.

## 7. Auth verification contract

- Actor identity is always `auth.uid()`; client actor IDs/emails are ignored.
- Current email and verification state are read server-side from `auth.users` for that exact Auth UUID, not from caller input and not from a stale client claim.
- Require `email_confirmed_at IS NOT NULL` and non-null current `email`.
- Normalize current Auth email using exactly `lower(btrim(email))` and compare with stored invitation normalization.
- No alias folding, Unicode normalization beyond the approved SQL expression, or permanent identity matching by email.
- Implement a narrow server-only helper returning only the current verified email comparison value to the RPC owner; it must not be executable by anon/authenticated directly.
- Verify actual column semantics and comparison parity on the pinned local Supabase runtime before enabling acceptance. If the Auth runtime does not support the stated semantics, stop and report; do not silently substitute another claim or normalization rule.

## 8. RPC contract

All mutating RPCs derive actor from `auth.uid()`, validate ownership server-side, use the common idempotency envelope, and return a stable typed result. No RPC accepts Coach/Athlete actor IDs.

| RPC | Input | Required behavior | Result projection |
|---|---|---|---|
| `create_coach_athlete_invitation` | `customer_id text, recipient_email text, message text nullable, idempotency_key text` | Validate input; email lock; Auth lock; lock/revalidate Customer; enforce one Pending per Coach/Customer; create immutable invitation, token hash, encrypted delivery intent, audit and receipt | Invitation ID, status, expiry, delivery state; no token hash or raw token |
| `list_my_coach_invitations` | `cursor_created_at timestamptz nullable, cursor_id uuid nullable, status text nullable, page_size int` | Coach-only stable keyset pagination; bounded page size; no secrets | Own invitation metadata only |
| `list_my_invitation_inbox` | `cursor_created_at timestamptz nullable, cursor_id uuid nullable, page_size int` | Require authenticated currently verified Auth email; query exact normalized email; no client-supplied email | Invitation ID, optional approved message, created/expiry, generic inviter label; no Customer ID, Coach ID, email or token |
| `resend_coach_athlete_invitation` | `invitation_id uuid, idempotency_key text` | Coach owner; Pending and unexpired; reuse same token/expiry; enqueue delivery attempt; no recipient/token mutation | Delivery queued/previous status |
| `revoke_coach_athlete_invitation` | `invitation_id uuid, idempotency_key text` | Coach owner; Pending only; terminal Revoked; clear encrypted delivery token; audit | Revoked state |
| `reject_coach_athlete_invitation` | `invitation_id uuid, idempotency_key text` | Verified recipient; Pending/unexpired; terminal Rejected; clear encrypted delivery token; notify Coach via outbox | Rejected state |
| `accept_coach_athlete_invitation` | `invitation_id uuid, raw_token text, idempotency_key text` | Apply §6 order; verify token/Auth/Customer; reject self-invite; resolve/create profile; check block; if blocked invalidate same-email group; otherwise reuse/reactivate/create mapping and relationship; accept winner and invalidate same-email competitors atomically | Minimal relationship ID/status; never Customer ID or token |
| `archive_coach_customer_athlete_mapping` | `mapping_id uuid, idempotency_key text` | Coach owner; Customer lock; reject while Active relationship exists; archive same row | Mapping ID/status |
| `reactivate_coach_customer_athlete_mapping` | `mapping_id uuid, idempotency_key text` | Coach owner; Customer valid; exact tuple; no conflicting active mapping; reactivate same row. Block is enforced at invitation creation/acceptance, not mapping maintenance | Mapping ID/status |
| `block_coach` | `invitation_id uuid, idempotency_key text` | Verified invitee with an existing Auth-linked AthleteProfile; derive Coach from immutable invitation; create block history; invalidate same-Coach/same-email Pending invitations; do not create a profile or revoke a relationship | Generic success; no block/profile disclosure |

Typed outcomes include: `invitation_unavailable`, `block_unavailable` (no existing Auth-linked AthleteProfile), `verified_email_required`, `recipient_email_mismatch`, `invitation_expired`, `customer_unavailable`, `active_relationship_exists`, `mapping_conflict`, `active_mapping_exists`, `relationship_must_be_revoked_first`, `self_invite_not_allowed`, `invitation_unavailable`, `idempotency_conflict`, `rate_limited`, `dependency_unavailable`.

Do not expose whether another Coach has an invitation, whether an unlinked AthleteProfile exists, the Customer ID, token hash, Auth email or mapping conflict details that identify another account.

## 9. RLS, grants and function security

- Enable and FORCE RLS on every new Coach–Athlete table.
- `anon`: no table grants, no RPC EXECUTE.
- `authenticated`: no direct INSERT/UPDATE/DELETE on identity, mapping, invitation, relationship, audit, idempotency or outbox tables.
- Sensitive reads use narrow RPC projections; no direct invitation SELECT by recipient email.
- AthleteProfile own-row SELECT may be granted through a strict `user_id = auth.uid()` policy; no client profile insert or Auth-link update.
- Create a dedicated `NOLOGIN NOBYPASSRLS` function-owner role for the new tables. Use SECURITY DEFINER only for narrowly scoped RPCs, fixed search_path, fully qualified object references, explicit actor checks and explicit EXECUTE grants.
- The Customer row-lock helper accepts an explicit immutable Coach ID only from the locked invitation context (or `auth.uid()` for Coach-initiated commands); it must not trust a client-supplied owner ID. The Auth email helper resolves only `auth.uid()`. Both helpers are separately owned, narrowly scoped SECURITY DEFINER helpers; execute is granted only to the function-owner role, never directly to anon/authenticated.
- Revoke function EXECUTE from PUBLIC by default. Grant authenticated only the user-facing RPCs. Worker-only outbox functions are not exposed to authenticated.
- Do not change RLS/grants on `coach_entities`, normalized legacy tables, `audit_events`, `idempotency_records` or any unrelated object.
- No service-role key is embedded in Flutter or returned from any RPC.

Exact policy/grant catalog assertions are part of the CA-02 verification suite; any privilege wider than this matrix is a blocker.

## 10. Migration and implementation sequence

Keep the implementation in reviewable dependency-ordered migrations. Exact filenames are created only during a separately authorized implementation phase.

1. Create dedicated function-owner role and schema helper functions; establish extension dependencies (`pgcrypto`) only if absent and supported.
2. Create `athlete_profiles` with NOT NULL unique Auth link and RESTRICT deletion.
3. Create mapping table and composite/partial unique targets.
4. Create invitation table, immutable fields, generated normalized email, state CHECKs and pending indexes.
5. Create relationship table and composite invitation/mapping FKs.
6. Create block-history, audit, idempotency and encrypted outbox tables.
7. Enable/FORCE RLS, policies and grants for every new table.
8. Create Auth/Customer/block coordination helpers and narrow lifecycle RPCs, including `block_coach`.
9. Add catalog, constraint, grant/RLS, Auth, acceptance and independent-session concurrency tests.
10. Add local-only GitHub Actions runtime workflow and retain evidence. Do not add a remote deployment step.

Migration must be additive. Do not rename/drop/change existing Coach tables, normalized legacy tables or unrelated grants/policies. Rollback must be a reviewed forward-repair plan where irreversible accepted invitations or relationship history exist; do not specify a destructive down migration that silently deletes business history.

## 11. Implementation task breakdown

The following tasks are the bounded RTI backlog. They are planning units, not GitHub issues or estimates.

| Task | Deliverable | Dependencies | Acceptance criteria | Verification | Estimate (person-days) |
|---|---|---|---|---|---:|
| RTI-01 Repository preflight | Exact source/migration references for Customer CRUD/delete, Supabase config, Auth usage, current schema and generated clients | None | No unreviewed assumption about Customer key, soft/hard delete or Auth columns; no normalized legacy table dependency | Static repository review; CA-01 inventory | 1.0–1.5 |
| RTI-02 Migration/runtime harness | Local-only GitHub Actions job, pinned CLI and PostgreSQL 17 stack, target guard | RTI-01 | Clean local replay from empty DB; no hosted link/secret/remote command; retained version and catalog evidence | MIG-001; CA-02 suites | 2.5–4.0 |
| RTI-03 Identity, mapping and block schema | AthleteProfile + mapping + block-history tables and constraints | RTI-01/02 | NOT NULL unique Auth link; RESTRICT deletion; immutable mapping tuple; active block-pair partial uniqueness; required composite/partial unique constraints | ID-001–ID-010, ID-035–ID-039; catalog tests | 2.0–3.0 |
| RTI-04 Invitation schema | Invite-first invitation table and full state truth table | RTI-03 | No profile/mapping FK; immutable Coach/Customer/recipient/token fields; one Pending per Coach/Customer; state CHECK matrix | ID-011–ID-018; constraint tests | 1.5–2.5 |
| RTI-05 Transactional support schema | Dedicated audit/idempotency/outbox tables; encrypted token delivery payload | RTI-02 | No reuse of Critical RLS tables; idempotency receipt is minimal; plaintext token absent from stored rows; ciphertext is worker-only | IDEM-001–003; catalog/security tests | 2.0–3.0 |
| RTI-06 RPC security boundary | Dedicated owner role, Auth/Customer/block helpers, fixed search_path and grants | RTI-03–05 | No direct client DML; actor from auth.uid; shared block-pair lock used by mapped create/accept/block; helpers not executable by clients; no unrelated policy changes | SEC-001–009, ID-035–ID-039; privilege matrix | 3.0–5.0 |
| RTI-07 Invitation and block commands | Create/list/inbox/resend/revoke/reject and `block_coach` RPCs | RTI-04–06 | Seven-day expiry; immutable recipient; same token/expiry on resend; block requires existing Auth-linked profile, invalidates same-Coach/same-email Pending group and creates no profile; privacy-safe projections | INV-001–INV-021; ID-039; IDEM tests | 4.0–6.0 |
| RTI-08 Verified acceptance and block enforcement | Acceptance RPC, profile resolution, block check, mapping, relationship, same-email invalidation | RTI-03–07 | PD-UX-06/07/08; blocked acceptance commits same-email invalidation before mapping/relationship writes; one profile/Auth; one active mapping Coach/Athlete; one active relationship/Athlete; all writes atomic | ID-016–ID-039; INV-022/023 | 3.0–5.0 |
| RTI-09 Mapping lifecycle | Archive/reactivate RPCs | RTI-03/06/08 | Archive blocked while relationship Active; reactivation requires valid Customer and uniqueness; stable mapping ID retained | Mapping lifecycle and concurrency tests | 1.0–2.0 |
| RTI-10 End-to-end verification and handover | Full test evidence, traceability update, rollback/forward-repair notes, owner review package | RTI-02–09 | All mandatory suites, including ID-035–ID-039 block/privacy/concurrency cases, pass in local disposable runtime; no Critical regression; evidence references exact commit/runtime/test IDs | CA-02; ID/INV/SEC/IDEM suites | 3.0–5.0 |

**Estimated engineering effort:** 23–37.5 person-days for RTI-01–RTI-10, plus a 15–20% implementation/integration contingency, giving a planning envelope of approximately **27–45 person-days**. This is effort, not elapsed calendar time. It assumes one experienced engineer, one bounded implementation branch, reuse of the current Flutter/Supabase conventions, no scope expansion, and that disposable GitHub Actions runners are available. It excludes external waiting time, production provisioning, legal/privacy decisions, release operations and remediation of the unrelated Critical RLS findings.

#### 11.1 Estimate basis and inspected repository touchpoints

The estimate is based on a read-only inspection of branch `feature/coach-athlete-schema-draft` and the following existing files and surfaces:

- Customer persistence and lifecycle: `lib/features/customers/data/customer_repository.dart`, `lib/features/customers/data/models/customer.dart`, `lib/features/customers/presentation/customer_detail_delete_handler.dart`, `lib/core/sync/offline_repository_support.dart`, `lib/core/storage/offline_local_store.dart`.
- Current remote persistence and Auth: `lib/core/remote/coach_entities_remote.dart`, `lib/core/remote/coach_entities_sync_coordinator.dart`, `lib/core/remote/coach_entities_migration_service.dart`, `lib/core/auth/supabase_bootstrap.dart`, `lib/core/data_catalog/coach_entity_row_contract.dart`.
- Database/configuration baseline: `supabase/config.toml`, seven tracked files under `supabase/migrations/`, including `20261003200000_coach_entities.sql` and `20261020122505_coach_entities_customer_maximal.sql`.
- Existing automated verification: `test/features/customers/customer_repository_test.dart`, `test/customer_row_version_test.dart`, `test/local_only/local_only_repositories_smoke_test.dart`, `.github/workflows/flutter-ci.yml`. The current Flutter workflow does not provide a Supabase/PostgreSQL migration replay or database-security test harness.
- Repository constraints: `AGENTS.md` and `pubspec.yaml` establish the Flutter/Dart conventions, Supabase client dependency and existing test workflow.

**Important preflight finding:** the inspected Flutter Customer delete path is a soft delete: `CustomerRepository.delete()` delegates to `OfflineRepositorySupport.markDeleted()`, which writes a `deleted = true` tombstone through `CoachEntitiesRemote.softDelete()`. The tracked `coach_entities` migration also grants authenticated users row-level DELETE under the owner policy, but no Flutter Customer hard-delete call path was found in the inspected repository paths. RTI-01 must confirm whether any external/admin/other-client hard-delete path exists before treating hard-delete race behavior as an observed application flow. This does not change the approved immutable Customer-reference design or authorize changes to existing Customer persistence.

The largest estimate ranges are RTI-06–RTI-08 because they combine PostgreSQL function ownership, least-privilege grants/RLS, Auth verification, transaction and advisory-lock ordering, privacy-safe RPC projections, and competing invitation/block concurrency. RTI-02 and RTI-10 include first-time database-specific CI setup and retained evidence; the existing Flutter CI is not a substitute.

These are initial planning estimates from inspected touchpoints, not task commitments. RTI-01 may refine the remaining ranges if it discovers additional Customer consumers, external delete paths, schema dependencies or incompatible Supabase runtime behavior.

## 12. Acceptance criteria for the bounded slice

The slice is functionally accepted only when all criteria below pass:

- **AC-ID-01:** One Auth UUID maps to at most one AthleteProfile; the profile's Auth link is server-only and NOT NULL.
- **AC-ID-02:** No email/name/phone lookup, claim or merge of unlinked profiles exists.
- **AC-MAP-01:** One Coach/Customer association exists across mapping history; no silent reassignment.
- **AC-MAP-02:** At most one non-archived mapping exists per Coach/Athlete across Customer rows.
- **AC-MAP-03:** Exact archived mapping is reactivated in place; conflicting mapping is rejected.
- **AC-MAP-04:** Mapping cannot be archived while its relationship is Active.
- **AC-INV-01:** Pending invitation contains no AthleteProfile or mapping reference.
- **AC-INV-02:** At most one Pending invitation exists per Coach/Customer; resend preserves recipient, token and expiry.
- **AC-INV-03:** Invitation token hash is 32-byte SHA-256; plaintext token is absent from database rows/logs; delivery ciphertext is accessible only to the trusted worker.
- **AC-INV-04:** Verified Auth email uses current server Auth state and exact lower(trim(email)) comparison; self-invitation is rejected.
- **AC-INV-05:** Customer is locked/revalidated before profile lookup; hard-delete/soft-delete races serialize correctly.
- **AC-CUST-01:** An archived Customer cannot receive a new invitation; acceptance revalidates archive state and invalidates the same-email Pending group as `customer_unavailable` if the Customer became archived after invitation creation. Mapping reactivation requires a non-archived Customer; mapping archival remains possible without a current Customer row.
- **AC-INV-06:** PD-UX-06 invalidates the same-email Pending group without profile/mapping/relationship side effects.
- **AC-INV-07:** PD-UX-07 preserves existing Active relationship and invalidates the same-email Pending group without new side effects.
- **AC-INV-08:** Successful acceptance creates/reuses exactly one profile, exact mapping and one Active relationship atomically.
- **AC-INV-09:** Different normalized email addresses are not grouped; the Active relationship unique constraint remains final backstop.
- **AC-SEC-01:** anon and unrelated Coach/Athlete cannot read or mutate protected data, including by direct ID.
- **AC-SEC-02:** No client can directly mutate lifecycle tables or execute helper/worker functions.
- **AC-IDEM-01:** Same key/same hash returns the same logical outcome; same key/different hash conflicts; replay reauthorizes resource-bearing projections.
- **AC-TX-01:** Any unexpected failure rolls back profile, mapping, relationship, invitation, idempotency, audit and outbox writes together.
- **AC-INV-10:** A mapped blocked target cannot receive a new invitation; an unmapped target may receive a Pending invitation without email-based profile lookup; blocked acceptance invalidates the same-email group with no mapping/relationship writes. Block history is Athlete-controlled and does not revoke an existing relationship.
- **AC-BLOCK-01:** Block is invoked from a verified Pending invitation only when an AthleteProfile already exists for `auth.uid()`; it derives Coach from the immutable invitation, invalidates same-Coach/same-email Pending invitations, and never creates a profile or mutates an existing relationship. If no profile exists, block is unavailable and rejection remains possible. Unblock and block-list UI/API are not implemented in this slice.
- **AC-BLOCK-02:** A block is checked at invitation creation only when an exact mapping identifies the Athlete; otherwise no email-based profile lookup occurs.
- **AC-BLOCK-03:** Verified acceptance checks the active block after Auth-linked profile resolution and before mapping/relationship writes; blocked acceptance invalidates the same-email Pending group with `coach_blocked`.
- **AC-BLOCK-04:** Block, mapped invitation creation and acceptance share the same pair advisory lock; concurrent outcomes follow lock acquisition order and cannot create a relationship after a committed block.
- **AC-BLOCK-05:** Direct table access and cross-Coach block enumeration are denied.
- **AC-BLOCK-06:** No unblock RPC, block-list projection or unblock UI is implemented in this slice; `removed_at` remains NULL and any future unblock behavior requires a separate product decision.
- **AC-REG-01:** Existing `coach_entities` Flutter behavior and owner-only policy remain unchanged.

## 13. Project Owner self-review and RTI decision

The Project Owner is the sole Product Owner, Engineering Owner and implementer. This document cannot mark the owner's self-review complete on their behalf.

Before changing the bounded slice status to **READY FOR IMPLEMENTATION**, the Project Owner must:
- **Completed 2026-12-18:** review the complete PR diff and confirm BASE/PD-UX decisions and MVP exclusions are intact (Project Owner confirmation);
- **Completed 2026-12-18:** accept the physical design target in §§3–10, including Auth deletion RESTRICT and encrypted outbox token handling;
- **Completed 2026-12-18:** approve/select the RTI-01–RTI-10 task sequence;
- **Completed 2026-12-18:** record initial task estimates from inspected repository touchpoints in §11.1;
- **Completed 2026-12-18:** confirm no unresolved product behavior remains in the bounded slice and that runtime/auth/security gates remain mandatory before database-change acceptance.

### Current readiness

**Specification completeness:** prepared for owner review.  
**Product ambiguity:** none identified within the bounded lifecycle contract; PD-UX-08 resolves the block/identity conflict.  
**Physical design:** §§3–10 approved by the Project Owner on 2026-12-18; runtime-specific validation remains mandatory.  
**Runtime evidence:** Not run; not represented as passed.  
**Owner self-review:** completed per Project Owner confirmation on 2026-12-18; physical design and RTI-01–RTI-10 plan approved; initial task estimates recorded in §11.1.  
**Migration/release readiness:** blocked by CA-02 and applicable external/security gates.

**Bounded slice status: READY FOR IMPLEMENTATION.** The Project Owner confirmed completion of the full PR-diff self-review and approved the physical design/task plan; initial estimates are recorded in §11.1. This readiness applies only to the bounded CA-03/CA-04 identity and mapping foundation. PD-UX-08 block persistence, RPCs and shared advisory-lock enforcement are included. It remains **NOT READY FOR MIGRATION** until CA-02 produces clean replay, catalog, Auth, RLS/grant and independent-session concurrency evidence. It remains **NOT READY FOR RELEASE** until D-05/D-07/D-09/D-10 and applicable security/operational gates are accepted.

## 14. Cursor handover prompt

Use this package and the normative logical contract as the source of truth. RTI-01 static repository preflight is complete against baseline `3f3f2351`; use its accepted report as the evidence source and do not repeat it unless the baseline changes. Before any RTI-02 work, verify the workspace baseline and preserve the exact repository/migration inventory, Customer key and soft/hard-delete findings. Do not use the normalized legacy tables or existing Critical RLS tables.

Implement only the task explicitly selected by the Project Owner. Preserve the schema and RPC contracts in §§3–10. Do not invent product behavior, change email normalization, add profile discovery, weaken RLS, expose tokens, add unapproved retention periods or widen scope. Keep every migration additive and local-runtime validated. Stop if current source code, Supabase Auth behavior, Vault/pgcrypto behavior or existing schema conflicts with this package; report the exact conflict and propose a bounded resolution. Never run a hosted migration, link production, mutate remote Supabase, deploy or claim a test passed without retained evidence and explicit authorization.

## 15. Source of truth and supersession

- Product: `docs/coach-athlete-experience.md` BASE-001–BASE-110, PD-UX-01–PD-UX-08.
- Logical lifecycle: `docs/coach-athlete-ca03-ca04-implementation-contract.md`.
- Physical implementation target: this document §§3–10.
- Runtime verification: `docs/coach-athlete-ca02-disposable-runtime-verification-contract.md`.
- Remote inventory/exception: `docs/coach-athlete-ca01-migration-ledger-reconciliation-runbook.md` and `docs/coach-athlete-ca01-ca02-environment-readiness.md`.
- Task sequencing: this document §11; broader roadmap remains in `coach-athlete-p5-implementation-handover.md`.

This package supersedes earlier statements that CA-03/CA-04 physical design choices remain wholly open, where the exact dispositions are now specified here. It does not supersede any approved product requirement or waive runtime, security, privacy or release gates.


## 15. Project Owner approval — physical design and RTI plan — 2026-12-18

The Project Owner explicitly approved the physical design target in §§3–10 and the RTI-01–RTI-10 task plan on 2026-12-18.

**Approval recorded:**
- Physical design target §§3–10 accepted for the bounded identity, invite-first mapping and invitation acceptance slice.
- RTI-01–RTI-10 accepted as the implementation task plan and handover sequence.
- PD-UX-08 block-history persistence, block RPC and shared block-pair advisory-lock enforcement are included in the approved bounded scope.
- MVP exclusions remain unchanged, including unblock behavior, block-list projection, account deletion and downstream CA-08/CA-09/CA-26 capabilities.

**Approval history:** this entry was initially recorded before completion of the full PR-diff review and estimate. Those activities were subsequently completed and accepted on 2026-12-18; the final owner review and estimates are recorded in §§11.1 and 13. The earlier pending wording is historical and is superseded by the current readiness statement below.

**Current readiness:** the Project Owner's full self-review, physical-design approval, RTI-01–RTI-10 task-plan approval and initial estimates are complete. The bounded CA-03/CA-04 identity and mapping foundation is **READY FOR IMPLEMENTATION**, as recorded in §13. RTI-01 read-only repository preflight is the first execution task; subsequent RTI tasks must be explicitly selected by the Project Owner in accordance with §14.

**Remaining gates:** this readiness does not mean READY FOR MIGRATION or READY FOR RELEASE. CA-02 disposable-runtime replay, Auth, Vault/pgcrypto, RLS/grants and independent-session concurrency evidence remain mandatory before executable database changes are accepted. Hosted/production migrations, remote Supabase mutation and deployment are not authorized by this package.

## 16. Project Owner decisions following RTI-01 — 2026-12-19

RTI-01 static repository preflight is complete and its acceptance criteria are satisfied against baseline `3f3f2351` (`origin/main` after fetch). The local checkout observed during preflight was at `19e332d`; the only difference to the analyzed baseline was RTI-package wording. No repository files were changed by RTI-01. This is a static preflight completion only; it does not establish migration readiness.

**D-01 — External hard-delete and normalized Customer writers: OPEN / UNKNOWN.** The repository contains no identified Flutter, Edge Function, GitHub Actions or script path that performs Customer hard DELETE. This does not prove that no external/admin/other-client actor exists, nor does it establish whether an external actor writes `public.customers`. Do not assume absence. Keep the question open and require an external-actor/consumer inventory before any migration or operational change that could depend on these paths. The current bounded slice must not modify `coach_entities`, normalized legacy tables, their grants or RLS.

**D-02 — Normative precedence: APPROVED.** BASE/PD-UX product requirements and the approved logical lifecycle contract remain authoritative for product behavior. Within that approved scope, this package §§3–10 is the authoritative physical implementation contract and prevails over conflicting companion material, P2 handover wording and the non-executable SQL draft. Those materials are subordinate references and cannot override this package or introduce additional behavior. This precedence does not authorize changing an approved product requirement or expanding the bounded slice; any such conflict must be raised to the Project Owner.

**D-03 — Archived Customer eligibility: APPROVED.** A Customer whose authoritative current state is `isArchived = true` is not eligible for a new Coach–Athlete invitation. Invitation acceptance must revalidate the Customer; if it became archived after invitation creation, invalidate the same-email Pending group with the existing `customer_unavailable` reason and create no profile, mapping or relationship side effect. Mapping reactivation also requires a non-archived Customer. Mapping archival remains possible when the historical Customer row is missing, deleted or archived. RTI-01 did not establish the authoritative persisted representation of `isArchived`; identifying and verifying that source is a prerequisite to implementing these checks. If no authoritative source exists or the state cannot be read safely, stop and report the gap rather than treating the Customer as active.

**D-04 — RTI-02 authorization: GRANTED — PREPARATION/HARNESS SCOPE ONLY (2026-12-19).** The Project Owner explicitly authorized RTI-02 — Migration/Runtime Harness on 2026-12-19. This authorizes only the bounded local/disposable runtime and verification-harness preparation described in `docs/coach-athlete-rti-02-migration-runtime-harness-task.md`. It does not authorize implementation of CA-03/CA-04 schema, functions or product behavior; hosted/production operations; remote Supabase mutation; production credentials; hosted project/branch creation; migration repair; deployment; or release. Runtime work must use an isolated GitHub-hosted runner and a local Supabase stack, with synthetic fixtures only. Any destructive command must fail closed unless the target is positively verified as local/disposable. Existing migration replay may be used to validate the harness; do not alter migration SQL/history or suppress a failure to obtain a green result. D-01 remains OPEN / UNKNOWN, and the authoritative persisted source for Customer `isArchived` remains an implementation prerequisite; neither may be resolved by assumption.
