# Coach–Athlete CA-03/CA-04 — Physical Schema and RPC Design Proposal

**Status:** Non-executable physical implementation target prepared; owner review and runtime validation pending  
**Date:** 2026-12-18  
**Normative logical contract:** `docs/coach-athlete-ca03-ca04-implementation-contract.md`  
**Related evidence:** CA-01 migration ledger runbook; CA-01/CA-02 environment readiness; CA-02 disposable runtime verification contract  
**Scope:** Athlete identity shell, Customer mapping, invitation, relationship and block foundation only

> **Safety:** This document is a design proposal, not a migration. It must not be copied into a production SQL editor or applied to Supabase. It does not claim PostgreSQL validity, Auth compatibility, RLS correctness or concurrency proof.

## 1. Purpose and design boundary

Translate the approved CA-03/CA-04 logical contract into a physical model that can be reviewed before executable DDL is authored.

The first slice is deliberately bounded to:
- one AthleteProfile identity shell linked to an authenticated Supabase Auth user;
- explicit Coach-owned Customer-to-Athlete mapping;
- invite-first Pending invitation persistence;
- Active/Revoked relationship lifecycle;
- Athlete-controlled Coach block records.

It does not persist AthleteProfile personal attributes, CoachProfile fields, goals, measurements, preferences, calendar entries, media, export or deletion workflows. Those are separate aggregates and are not implicit columns in this slice.

## 2. Existing data boundary

### 2.1 Customer source

The current inspected Flutter path stores Customer entities in `public.coach_entities`:
- owner: `user_id`;
- entity discriminator: `type = 'customer'`;
- Customer key: `id`;
- lifecycle: `deleted = false`;
- JSON payload: `payload`.

The relational Coach–Athlete schema must not invent a relational FK to a Customer row that does not exist as a normalized PostgreSQL table in the current repository contract. The proposed `customer_id` is an immutable text reference to the `coach_entities.id` value.

Every invitation create/accept/mapping command must validate the authoritative Customer row using the authenticated Coach owner, type, ID and non-deleted state. The database transaction must re-read this state after acquiring the agreed lock.

### 2.2 Non-interference

The remote database also contains normalized Coach tables whose provenance and external consumers are not established. The first slice must not:
- read or write those normalized tables;
- migrate or consolidate their data;
- delete or rename them;
- change their grants or RLS;
- assume their rows are equivalent to JSONB Customer records.

The `access_waitlist` migration-history gap is a separately accepted historical exception. No repair or replay is part of this design.

## 3. Proposed aggregates and relational invariants

The following is the proposed logical-to-physical mapping. Names are consistent with the existing review draft unless a redesign is required by the approved lifecycle.

### 3.1 `athlete_profiles` — identity shell

| Field | Proposed type | Constraint / meaning |
|---|---|---|
| `id` | uuid | Primary key, server generated |
| `user_id` | uuid | Unique Auth user link; server controlled; nullable only if legacy/unlinked profile support is retained |
| `created_at` | timestamptz | Server generated |
| `updated_at` | timestamptz | Server maintained |

Invariants:
- A non-null Auth user ID links to at most one AthleteProfile.
- No email, name or phone column is used for identity resolution.
- Clients cannot insert profiles or set/change `user_id`.
- Acceptance resolves only by `auth.uid()`; if absent, it creates and links exactly one profile in the acceptance transaction.
- No personal profile attributes are introduced in this slice.

**Unresolved D-05 dependency:** the Auth-user FK delete action and behavior for Auth deletion/recreation are not approved. Do not select `CASCADE`, `SET NULL` or a custom deletion flow in executable DDL until the account-deletion/retention policy is decided. The default must not silently unlink or delete identity history.

### 3.2 `coach_customer_athlete_mappings` — explicit mapping

| Field | Proposed type | Constraint / meaning |
|---|---|---|
| `id` | uuid | Stable mapping primary key |
| `coach_user_id` | uuid | Immutable Coach Auth identity |
| `customer_id` | text | Immutable reference to `coach_entities.id`; no FK to JSONB |
| `athlete_profile_id` | uuid | Immutable FK to AthleteProfile |
| `created_at` | timestamptz | Server generated |
| `archived_at` | timestamptz nullable | Null means non-archived |
| `archived_by` | uuid nullable | Server-derived actor; only set on archive |

Required constraints:
- Unique `(coach_user_id, customer_id)` across mapping history; a Customer cannot silently be rebound to a different Athlete.
- Unique composite target `(id, coach_user_id, athlete_profile_id)` for relationship integrity.
- Partial unique `(coach_user_id, athlete_profile_id)` where `archived_at IS NULL`; at most one non-archived mapping per Coach/Athlete across Customer rows.
- No invitation-time mapping row. Insert/reactivate only during successful verified acceptance.
- Exact tuple reuse; exact archived tuple reactivation preserves the same mapping ID.
- No silent reassignment or duplicate mapping generation.

Archive reason/audit detail should be held in the existing audit model unless a separate requirement justifies a mapping-specific history table. Do not add a new history aggregate by default.

### 3.3 `coach_athlete_invitations` — invite-first persistence

| Field | Proposed type | Constraint / meaning |
|---|---|---|
| `id` | uuid | Primary key |
| `coach_user_id` | uuid | Immutable inviting Coach |
| `customer_id` | text | Immutable Customer identifier; deliberately no cascading FK |
| `recipient_email` | text | Immutable delivery address |
| `recipient_email_normalized` | text generated | `lower(btrim(recipient_email))`; Auth compatibility must be tested |
| `token_hash` | bytea | Unique; raw token never persisted |
| `status` | text | Pending, Accepted, Rejected, Revoked, Expired, Invalidated |
| `message` | text nullable | Existing approved content/length limits |
| `created_at` | timestamptz | Server generated |
| `expires_at` | timestamptz | Server generated; seven-day rule |
| `responded_at` | timestamptz nullable | Accepted/Rejected terminal response timestamp |
| `revoked_at` | timestamptz nullable | Revoked transition timestamp |
| `expired_at` | timestamptz nullable | Expired transition timestamp |
| `invalidated_at` | timestamptz nullable | Invalidated transition timestamp |
| `invalidated_reason` | text nullable | Controlled reason code; no sensitive details |

Mandatory absence:
- no `athlete_profile_id`;
- no `mapping_id`;
- no FK that requires profile or mapping creation before acceptance.

Required indexes/constraints:
- unique `token_hash`;
- partial unique `(coach_user_id, customer_id)` where status is Pending: at most one Pending invitation for a Coach/Customer;
- index on `(recipient_email_normalized, status, expires_at)` for same-email group coordination;
- state/timestamp CHECK constraints derived from the approved truth table;
- raw and normalized recipient fields immutable after issue.

The invitation's Customer ID is retained even if the Customer is hard-deleted. Acceptance must revalidate current Customer existence, type, deletion and ownership. Customer deletion must not cascade-delete Pending invitations.

### 3.4 `coach_athlete_relationships` — accepted relationship generation

| Field | Proposed type | Constraint / meaning |
|---|---|---|
| `id` | uuid | Primary key |
| `coach_user_id` | uuid | Immutable Coach |
| `athlete_profile_id` | uuid | Immutable AthleteProfile |
| `mapping_id` | uuid | Required accepted mapping |
| `invitation_id` | uuid | Unique accepted invitation provenance |
| `status` | text | Active or Revoked |
| `activated_at` | timestamptz | Server generated |
| `revoked_at` | timestamptz nullable | Required only when Revoked |
| `revoked_by` | uuid nullable | Server-derived actor |
| `created_at` | timestamptz | Server generated |

Required constraints:
- Composite FK from `(mapping_id, coach_user_id, athlete_profile_id)` to the mapping composite target.
- FK from `(invitation_id, coach_user_id)` to a unique invitation target `(id, coach_user_id)`. The acceptance RPC must additionally prove that invitation Customer ID equals mapping Customer ID before inserting the relationship.
- Unique `invitation_id`; one invitation can establish at most one relationship.
- Partial unique `athlete_profile_id` where status is Active; at most one Active Coach relationship per Athlete.
- Revoked is terminal; a later relationship is a new generation and requires a new invitation.

Do not add an FK from invitation to mapping or profile. The relationship is the first point at which mapping/profile binding is persisted.

### 3.5 `athlete_coach_blocks` — active block history

Include the block foundation in the bounded identity/invitation slice to implement approved PD-UX-08:
- `id uuid PK`, `athlete_profile_id uuid NOT NULL`, `coach_user_id uuid NOT NULL`, `created_at timestamptz NOT NULL`, `removed_at timestamptz NULL`;
- FKs to `athlete_profiles(id)` and `auth.users(id)` with `ON DELETE RESTRICT`;
- partial UNIQUE `(athlete_profile_id, coach_user_id) WHERE removed_at IS NULL`; re-block after unblock creates a new history row;
- Athlete-only `block_coach(invitation_id, idempotency_key)` and `unblock_coach(block_id, idempotency_key)` RPCs; actor/profile are derived from `auth.uid()`, Coach is derived from the immutable Pending invitation after current verified-email validation; block invalidates same-Coach/same-email Pending invitations;
- shared namespaced transaction advisory lock for the `(athlete_profile_id, coach_user_id)` pair across block, unblock, mapped invitation creation and verified acceptance, preventing absent-row races;
- no direct client table access and no Coach visibility into block existence;
- a block prevents a new relationship but does not revoke an existing relationship.

## 4. Invitation state and timestamp contract

The final CHECK expression must encode the following truth table; it must not allow contradictory terminal timestamps.

| Status | Required timestamp | Forbidden terminal timestamps |
|---|---|---|
| Pending | none | responded/revoked/expired/invalidated |
| Accepted | responded_at | revoked/expired/invalidated |
| Rejected | responded_at | revoked/expired/invalidated |
| Revoked | revoked_at | responded/expired/invalidated |
| Expired | expired_at | responded/revoked/invalidated |
| Invalidated | invalidated_at | responded/revoked/expired |

The invalidation reason is a small allowlisted code, such as `customer_unavailable` or `active_relationship_exists`; do not store profile existence, Auth email or other sensitive diagnostic detail.

Acceptance of an expired Pending invitation must commit the Expired transition before returning its typed outcome. A raised exception must not roll back the terminal transition.

## 5. RPC and transaction design

All mutating functions derive actor identity from `auth.uid()`; no caller-supplied actor ID is trusted.

| RPC | Input | Transaction contract |
|---|---|---|
| `create_coach_athlete_invitation` | customer_id, recipient_email, optional message, idempotency_key | Acquire normalized-email coordination lock; lock/revalidate owned Customer; enforce one Pending per Coach/Customer; persist immutable invite; write audit/outbox intent atomically |
| `list_my_coach_invitations` | cursor, limit | Coach-owned invitation projection only; never expose token hash |
| `list_my_invitation_inbox` | cursor, limit | Resolve current verified Auth email server-side; return minimal same-email invitations only; no broad table SELECT |
| `revoke_coach_athlete_invitation` | invitation_id, idempotency_key | Lock invitation; require owner + Pending; commit Revoked transition |
| `reject_coach_athlete_invitation` | invitation_id, idempotency_key | Verify current Auth email and token/recipient; require Pending and unexpired; commit Rejected |
| `accept_coach_athlete_invitation` | invitation_id, raw_token, idempotency_key | Apply global lock order; validate token/Auth email/Customer before profile lookup; resolve/create Auth-linked profile; reuse/reactivate/create mapping; enforce Active relationship uniqueness; accept winner and invalidate same-email Pending competitors atomically |
| `revoke_coach_athlete_relationship` | relationship_id, idempotency_key | Authorize party; commit Revoked and freeze InProgress executions in the same transaction |

Exact SQL function names/argument types, return types, lock-key hash, dedicated function owner and EXECUTE grants are proposed implementation details. They must be reconciled with the normative CA-03/CA-04 contract and validated against the pinned PostgreSQL/Supabase runtime before executable DDL.

### 5.1 Global lock order

Use the order already approved in the logical contract:
1. normalized-recipient-email transaction advisory lock;
2. Auth-user transaction advisory lock;
3. Customer row(s), stable ID order;
4. invitation rows, stable ID order;
5. AthleteProfile row;
6. mapping rows, stable tuple order;
7. Active relationship check/insert;
8. invitation transitions, audit and outbox intents.

The exact advisory-lock key encoding/hash and collision behavior require implementation specification and concurrency tests. No process-local/client lock substitutes for database coordination.

## 6. RLS and grants design

Default-deny baseline for every new table:
- Enable RLS.
- Revoke all from `anon`.
- Revoke direct client INSERT/UPDATE/DELETE from `authenticated`.
- Grant only the minimum SELECT privileges required by the UI.
- Mutations go through narrow server-side RPCs with fixed `search_path`, explicit owner and least-privilege EXECUTE grants.
- Revoke function EXECUTE from PUBLIC before granting intended roles.
- No service-role credential in Flutter.
- RLS is defense in depth; every RPC independently derives and validates actor/resource authorization.

Read projections:
- Coach: own mappings, own invitations and own relationship metadata.
- Athlete: own linked profile and own relationship history; no mapping rows or Customer IDs.
- Athlete invitation inbox: narrow RPC filtered by current verified Auth email; no broad SELECT based on a client-supplied email.
- Audit, idempotency and outbox: no general client access.

Exact policy predicates, grants and function owner are not approved by this proposal; they must be written as a least-privilege matrix and validated with anon, two independent authenticated users and trusted server role tests.

## 7. Physical migration sequence proposal

The migration sequence should be dependency ordered and split into reviewable units:
1. AthleteProfile identity shell and unique Auth-user link (after D-05 FK deletion behavior is decided).
2. Customer mapping table, composite targets and partial uniqueness.
3. Invite-first invitation table with no profile/mapping FK and full state/timestamp constraints.
4. Relationship table and accepted mapping/invitation integrity.
5. Athlete block table and indexes.
6. RLS, grants, helper functions and narrow RPCs.
7. Catalog/RLS/constraint/acceptance/concurrency tests.

Do not combine unrelated Coach legacy-table RLS remediation into these migrations. Track the three existing Critical RLS findings as a separate security work package with its own external-consumer inventory and explicit production authorization.

## 8. Open technical decisions and validation gates

| ID | Open item | Required resolution |
|---|---|---|
| PHY-01 | Auth user FK delete behavior | D-05/Platform decision for deletion, retention, legal hold and identity history |
| PHY-02 | Auth verified-email source and canonicalization | Pinned-runtime proof of current Auth email/verification fields and compatibility with `lower(btrim(email))` |
| PHY-03 | Advisory-lock key encoding/hash | Specify deterministic server-side encoding; test same-email and same-Auth races with independent sessions |
| PHY-04 | Invitation state/timestamp CHECK | Translate §4 truth table to PostgreSQL CHECKs and test every valid/invalid combination |
| PHY-05 | Function ownership/search_path/EXECUTE | Least-privilege role and exact grants validated on Supabase |
| PHY-06 | Customer hard-delete race | Confirm supported Customer delete behavior and prove no invitation cascade/lost invalidation |
| PHY-07 | Composite FK and partial uniqueness | Validate all target unique indexes, FK dependency order and concurrent insert/reactivation behavior |
| PHY-08 | Audit/outbox/idempotency physical shape | Reconcile existing review draft with approved minimal payload/retention and same-transaction requirements |

None of these open items permits changing product behavior. If an item cannot be validated in the available environment, retain it as an explicit implementation gate.

## 9. Acceptance criteria for physical-design completion

- [ ] Every table/column is traceable to CA-03/CA-04 or an approved BASE/PD-UX requirement.
- [ ] Pending invitation has no AthleteProfile or mapping FK.
- [ ] Customer ID is immutable on invitation and survives Customer deletion; no cascade can remove Pending invitations.
- [ ] Mapping stable identity, exact reactivation, one-active-mapping and no-reassignment invariants are enforceable.
- [ ] Relationship composite integrity proves Coach/Athlete mapping; acceptance RPC proves invitation Customer matches mapping Customer.
- [ ] One Active relationship per Athlete is enforced by a partial unique constraint.
- [ ] Invitation state/timestamp CHECKs cover every terminal state and invalid combination.
- [ ] RLS/grants matrix covers anon, Coach owner, unrelated Coach, linked Athlete and trusted worker.
- [ ] Every RPC has exact input/output, actor derivation, authorization, lock order, transaction effects, idempotency, typed errors and privacy projection.
- [ ] Migration order, forward-repair and rollback/roll-forward strategy are documented.
- [ ] CA-02 clean replay, catalog, RLS and independent-session concurrency tests pass before migration acceptance/deployment.

## 10. Current disposition

**Physical design proposal prepared — not approved as final DDL.** This closes the documentation gap between the logical CA-03/CA-04 contract and the obsolete first-draft schema shape. The existing `docs/sql/coach-athlete-schema-review.sql` remains explicitly non-executable and must not be used as a migration baseline until it is reconciled with this proposal.

The proposal is ready for Project Owner review and task refinement. It is not PostgreSQL-validated, Auth-validated, migration-ready, or release-ready. CA-02 runtime evidence is still Not run. A GitHub Actions local-runtime route is documented in CA-02 §15; the dedicated workflow and test harness have not yet been implemented or executed.

No code, migration, test, CI workflow, Supabase project/branch or remote database change was created or executed.

## 11. RTI physical-design disposition — 2026-12-18

This section supersedes the earlier open-item disposition in §§8–10 where the exact physical target is now defined. The complete implementation contract, including columns, keys, RPC signatures, security boundary, transaction order and acceptance criteria, is in **`docs/coach-athlete-ca03-ca04-rti-implementation-package.md`**. That package is the implementation target; this proposal remains a design companion and is not executable SQL.

| ID | Physical decision | Rationale / boundary | Remaining proof |
|---|---|---|---|
| PHY-01 | `athlete_profiles.user_id` is NOT NULL, UNIQUE and references `auth.users(id) ON DELETE RESTRICT`. No unlinked profile is created by this slice. | No legacy Coach–Athlete profile table exists in the inspected remote schema. RESTRICT prevents silent unlink/cascade. Account deletion/recreation is outside this slice and remains D-05 gated. | Verify FK behavior and deletion failure mode on the pinned local Supabase runtime. |
| PHY-02 | Acceptance reads current `auth.users.email` and `email_confirmed_at` for `auth.uid()`; require verified email and exact `lower(btrim(email))` equality. | Prevent stale client/JWT email and preserve approved canonicalization without alias folding. | Verify Auth columns and behavior on pinned runtime; no acceptance activation before proof. |
| PHY-03 | Use `pg_advisory_xact_lock(pg_catalog.hashtextextended(namespace || ':' || canonical_value, 0))` for recipient-email and Auth-user keys. | Deterministic within the database runtime; collisions only over-serialize; transaction scope removes cleanup. | Independent-session same-email and same-Auth races on PostgreSQL 17. |
| PHY-04 | Implement the full six-state invitation/timestamp truth table in CHECK constraints; enforce legal transitions and immutable fields in server-only RPCs. | CHECKs enforce row consistency; transition legality remains transactional server behavior. | Valid/invalid state matrix and direct-DML denial tests. |
| PHY-05 | Dedicated `NOLOGIN NOBYPASSRLS` function-owner role; FORCE RLS on new tables; narrowly scoped SECURITY DEFINER RPCs/helpers, fixed search_path, fully qualified objects and explicit EXECUTE grants. | Avoid broad client DML and avoid reusing existing Critical RLS tables. The Customer helper uses the invitation's immutable Coach ID, not the accepting Athlete's `auth.uid()`. | Catalog, privilege and anon/two-user/worker role matrix. |
| PHY-06 | No FK to JSONB Customer. Lock the exact `coach_entities(user_id,type,id)` row with `FOR UPDATE`; use invitation's immutable Coach ID during acceptance and `auth.uid()` for Coach commands. | Existing soft-delete UPDATE, owner transfer and hard DELETE serialize on the same row lock. Pending invitation survives Customer deletion; PD-UX-06 commits group invalidation if Customer is unavailable. | Verify helper behavior and concurrent delete/transfer/acceptance in disposable runtime. Do not change `coach_entities` policies/grants. |
| PHY-07 | Use the composite/partial unique targets and matching relationship FKs defined in the RTI package. | Enforces same Coach/Customer/Profile identity across mapping, invitation and relationship without a pre-acceptance profile/mapping FK. | PostgreSQL catalog validation, duplicate fixtures and concurrent mapping/relationship insertion. |
| PHY-08 | Use dedicated `coach_athlete_audit_events`, `operation_idempotency` and `notification_outbox`; encrypt delivery token in the server-only outbox using Vault-managed key + pgcrypto, never store plaintext token. | Avoid existing `audit_events`/`idempotency_records` with Critical RLS findings and unknown external consumers. Encrypted token permits same-token resend without plaintext persistence. | Verify Vault/pgcrypto behavior, key access/version handling and ciphertext clearing in local runtime; production key/provider remains separately provisioned. |
| PHY-09 | Include `athlete_coach_blocks` with partial active-pair uniqueness and Athlete-only block/unblock RPCs. Use exactly `pg_advisory_xact_lock(pg_catalog.hashtextextended('coach-athlete:block:' || athlete_profile_id::text || ':' || coach_user_id::text, 0))` for the Athlete/Coach pair in block, unblock, mapped invitation creation and verified acceptance. | Enforces PD-UX-08 without email-based profile discovery; blocks new relationship establishment but does not revoke an existing relationship. | Verify lock serialization for absent/present block rows, mapped invitation denial, blocked acceptance invalidation, privacy-safe outcomes and block/unblock RLS/grants. |

### 11.1 Scope correction

The block-history table and Athlete block/unblock commands required by PD-UX-08 are included in this bounded identity/invitation slice. Broader relationship revocation/freeze/archive behavior remains downstream CA-08 scope. For an exact existing mapping, check the block before invitation creation/delivery; without a mapping, do not perform email-based profile discovery and allow a Pending invitation. Verified acceptance checks the block after Auth-linked profile resolution and invalidates the same-email Pending group with no mapping/relationship writes when blocked.

### 11.2 RTI interpretation

The physical design, including PD-UX-08 block persistence and shared pair-lock behavior, is specified sufficiently for owner review. It is not PostgreSQL-validated, Auth-validated or migration-ready. CA-02 runtime, Auth, Vault/pgcrypto, RLS/grants and independent-session concurrency evidence remain mandatory before accepting or deploying executable database changes.

**Current disposition:** physical implementation target prepared; Project Owner self-review pending. No code, executable migration, test harness, CI workflow or remote database change was created by this update.
