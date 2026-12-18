-- DESIGN WARNING (2026-12-18): NON-EXECUTABLE REVIEW DRAFT.
-- Normative invite-first identity/mapping contract:
--   docs/coach-athlete-ca03-ca04-implementation-contract.md
-- Current non-executable physical design proposal:
--   docs/coach-athlete-ca03-ca04-physical-design-proposal.md
-- This draft still contains pre-acceptance AthleteProfile/Mapping dependencies and MUST NOT
-- be used as a migration baseline. Reconcile all FKs, unique indexes, Customer deletion
-- behavior, lock ordering and RLS against CA-01/CA-02 evidence before producing executable DDL.

-- PowerCoach Studio: Coach/Athlete relational schema proposal
-- REVIEW DRAFT ONLY. Not applied to Supabase. RLS/RPC intentionally separate.
-- BLOCKING DESIGN ISSUE: current mapping/invitation DDL requires athlete_profile_id
-- before invitation acceptance, which conflicts with PD-UX-01 (resolve/create profile
-- only during verified acceptance). Approved PD-UX-05 requires that no mapping row be
-- created while an invitation is Pending; the invitation must retain immutable
-- Coach-owned Customer context and acceptance creates the mapping atomically.
-- Approved PD-UX-04 groups Pending invitations by lower(trim(recipient_email)), with
-- no alias folding and atomic invalidation on successful acceptance. This draft does
-- NOT represent the approved lifecycle and is NOT a migration baseline. Reconcile
-- pending-invitation persistence, mapping constraints and lock order, then collect
-- CA-01/CA-02 environment evidence before authoring executable migrations.
-- Existing public.coach_entities remains unchanged and owner-only.

begin;

-- 001 Identity and legacy Customer mapping
create table if not exists public.athlete_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, user_id)
);

create table if not exists public.coach_customer_athlete_mappings (
  id uuid primary key default gen_random_uuid(),
  coach_user_id uuid not null references auth.users(id) on delete restrict,
  customer_id text not null check (length(btrim(customer_id)) > 0),
  athlete_profile_id uuid not null references public.athlete_profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (coach_user_id, customer_id),
  unique (id, coach_user_id, athlete_profile_id)
);
create index if not exists ix_customer_athlete_mapping_profile
  on public.coach_customer_athlete_mappings(athlete_profile_id);
-- No FK to coach_entities: Customer is stored in JSONB. RPC must verify its owner/type/id.

-- 002 Invitations, relationships and blocks
create table if not exists public.coach_athlete_invitations (
  id uuid primary key default gen_random_uuid(),
  coach_user_id uuid not null references auth.users(id) on delete restrict,
  mapping_id uuid not null,
  athlete_profile_id uuid not null,
  recipient_email text not null check (length(btrim(recipient_email)) > 3),
  recipient_email_normalized text generated always as (lower(btrim(recipient_email))) stored,
  token_hash bytea not null unique check (octet_length(token_hash) >= 32),
  status text not null default 'pending'
    check (status in ('pending','accepted','rejected','revoked','expired','invalidated')),
  message text check (message is null or length(message) <= 4000),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '7 days'),
  responded_at timestamptz,
  revoked_at timestamptz,
  expired_at timestamptz,
  invalidated_at timestamptz,
  foreign key (mapping_id, coach_user_id, athlete_profile_id)
    references public.coach_customer_athlete_mappings(id, coach_user_id, athlete_profile_id),
  check (expires_at > created_at),
  check (status <> 'revoked' or revoked_at is not null),
  check (status <> 'expired' or expired_at is not null),
  check (status <> 'invalidated' or invalidated_at is not null),
  -- Composite target for the relationship FK: prevents cross-coach/profile invitation binding.
  unique (id, coach_user_id, athlete_profile_id, mapping_id)
);
create unique index if not exists ux_invitation_pending_per_mapping
  on public.coach_athlete_invitations(coach_user_id, mapping_id) where status = 'pending';
create index if not exists ix_invitation_recipient_status
  on public.coach_athlete_invitations(recipient_email_normalized, status, expires_at);

create table if not exists public.coach_athlete_relationships (
  id uuid primary key default gen_random_uuid(),
  coach_user_id uuid not null references auth.users(id) on delete restrict,
  athlete_profile_id uuid not null references public.athlete_profiles(id) on delete restrict,
  mapping_id uuid not null,
  invitation_id uuid not null unique,
  status text not null default 'active' check (status in ('active','revoked')),
  activated_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  foreign key (mapping_id, coach_user_id, athlete_profile_id)
    references public.coach_customer_athlete_mappings(id, coach_user_id, athlete_profile_id),
  foreign key (invitation_id, coach_user_id, athlete_profile_id, mapping_id)
    references public.coach_athlete_invitations(id, coach_user_id, athlete_profile_id, mapping_id),
  unique (id, coach_user_id, athlete_profile_id),
  check ((status = 'active' and revoked_at is null and revoked_by is null) or
         (status = 'revoked' and revoked_at is not null and revoked_by is not null))
);
create unique index if not exists ux_one_active_coach_per_athlete
  on public.coach_athlete_relationships(athlete_profile_id) where status = 'active';
create index if not exists ix_relationship_coach_status
  on public.coach_athlete_relationships(coach_user_id, status, created_at desc);
create index if not exists ix_relationship_athlete_status
  on public.coach_athlete_relationships(athlete_profile_id, status, created_at desc);
-- No-self relation must be checked against athlete_profiles.user_id inside RPC;
-- profile UUID is not the Auth user UUID.

create table if not exists public.athlete_coach_blocks (
  id uuid primary key default gen_random_uuid(),
  athlete_profile_id uuid not null references public.athlete_profiles(id) on delete cascade,
  coach_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  removed_at timestamptz,
  check (removed_at is null or removed_at >= created_at)
);
create unique index if not exists ux_active_athlete_coach_block
  on public.athlete_coach_blocks(athlete_profile_id, coach_user_id) where removed_at is null;

-- 003 Immutable athlete-specific publications
create table if not exists public.workout_publications (
  id uuid primary key default gen_random_uuid(),
  relationship_id uuid not null,
  coach_user_id uuid not null references auth.users(id) on delete restrict,
  athlete_profile_id uuid not null references public.athlete_profiles(id) on delete restrict,
  source_plan_id text not null check (length(btrim(source_plan_id)) > 0),
  version integer not null check (version > 0),
  status text not null default 'published' check (status in ('published','superseded','withdrawn')),
  snapshot jsonb not null check (jsonb_typeof(snapshot) = 'object'),
  snapshot_schema_version integer not null default 1 check (snapshot_schema_version > 0),
  published_at timestamptz not null default now(),
  starts_on date,
  ends_on date,
  withdrawn_at timestamptz,
  superseded_at timestamptz,
  superseded_by_publication_id uuid references public.workout_publications(id) on delete restrict,
  created_at timestamptz not null default now(),
  foreign key (relationship_id, coach_user_id, athlete_profile_id)
    references public.coach_athlete_relationships(id, coach_user_id, athlete_profile_id),
  foreign key (superseded_by_publication_id, relationship_id, athlete_profile_id)
    references public.workout_publications(id, relationship_id, athlete_profile_id),
  unique (id, relationship_id, athlete_profile_id),
  unique (relationship_id, source_plan_id, version),
  check (ends_on is null or starts_on is null or ends_on >= starts_on),
  check (superseded_by_publication_id is null or superseded_by_publication_id <> id),
  check ((status = 'published' and withdrawn_at is null and superseded_at is null and superseded_by_publication_id is null) or
         (status = 'withdrawn' and withdrawn_at is not null and superseded_at is null and superseded_by_publication_id is null) or
         (status = 'superseded' and withdrawn_at is null and superseded_at is not null and superseded_by_publication_id is not null))
);
create unique index if not exists ux_current_publication_per_relationship_plan
  on public.workout_publications(relationship_id, source_plan_id) where status = 'published';
create index if not exists ix_publication_athlete_timeline
  on public.workout_publications(athlete_profile_id, published_at desc);

create table if not exists public.workout_publication_media (
  id uuid primary key default gen_random_uuid(),
  publication_id uuid not null references public.workout_publications(id) on delete restrict,
  media_key text not null,
  object_version text not null,
  media_type text not null,
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz not null default now(),
  unique (publication_id, media_key, object_version)
);

-- 004 Executions and append-only corrections
create table if not exists public.workout_executions (
  id uuid primary key default gen_random_uuid(),
  publication_id uuid not null,
  relationship_id uuid not null,
  athlete_profile_id uuid not null,
  session_key text not null check (length(btrim(session_key)) > 0),
  status text not null default 'in_progress'
    check (status in ('in_progress','completed','abandoned')),
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  abandoned_at timestamptz,
  frozen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  row_version bigint not null default 1 check (row_version > 0),
  foreign key (publication_id, relationship_id, athlete_profile_id)
    references public.workout_publications(id, relationship_id, athlete_profile_id),
  unique (id, relationship_id, athlete_profile_id),
  check (status <> 'completed' or completed_at is not null),
  check (status <> 'abandoned' or abandoned_at is not null),
  check (status = 'in_progress' or frozen_at is null)
);
create unique index if not exists ux_execution_one_in_progress
  on public.workout_executions(athlete_profile_id, publication_id, session_key)
  where status = 'in_progress' and frozen_at is null;
create index if not exists ix_execution_athlete_history
  on public.workout_executions(athlete_profile_id, started_at desc);

create table if not exists public.workout_execution_exercises (
  id uuid primary key default gen_random_uuid(),
  execution_id uuid not null references public.workout_executions(id) on delete restrict,
  publication_exercise_key text,
  name_snapshot text not null check (length(btrim(name_snapshot)) > 0),
  position integer not null check (position >= 0),
  status text not null default 'pending' check (status in ('pending','completed','skipped')),
  is_extra boolean not null default false,
  notes text,
  created_at timestamptz not null default now(),
  unique (execution_id, position),
  check (is_extra or publication_exercise_key is not null)
);

create table if not exists public.workout_execution_sets (
  id uuid primary key default gen_random_uuid(),
  execution_exercise_id uuid not null references public.workout_execution_exercises(id) on delete restrict,
  position integer not null check (position >= 0),
  reps integer not null check (reps > 0),
  load_value numeric(12,3) check (load_value is null or load_value >= 0),
  load_unit text,
  rpe numeric(3,1) check (rpe is null or (rpe >= 0 and rpe <= 10 and rpe * 2 = trunc(rpe * 2))),
  notes text,
  performed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (execution_exercise_id, position),
  check ((load_value is null and load_unit is null) or
         (load_value is not null and load_unit in ('kg','lb')))
);

create table if not exists public.workout_execution_revisions (
  id uuid primary key default gen_random_uuid(),
  execution_id uuid not null references public.workout_executions(id) on delete restrict,
  target_type text not null check (target_type in ('execution','exercise','set')),
  target_id uuid not null,
  field_path text not null check (length(btrim(field_path)) > 0),
  old_value jsonb,
  new_value jsonb,
  author_user_id uuid not null references auth.users(id) on delete restrict,
  reason text,
  created_at timestamptz not null default now(),
  revision_sequence bigint not null check (revision_sequence > 0),
  unique (execution_id, revision_sequence)
);
create index if not exists ix_execution_revision_timeline
  on public.workout_execution_revisions(execution_id, revision_sequence);

-- 005 Notifications, audit, idempotency and outbox
create table if not exists public.user_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  event_id uuid not null,
  event_type text not null,
  resource_type text not null,
  resource_id uuid not null,
  payload jsonb not null default '{}'::jsonb check (jsonb_typeof(payload) = 'object'),
  read_at timestamptz,
  created_at timestamptz not null default now(),
  unique (recipient_user_id, event_id)
);
create index if not exists ix_user_notifications_inbox
  on public.user_notifications(recipient_user_id, created_at desc) where read_at is null;

create table if not exists public.coach_athlete_audit_events (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null unique,
  actor_user_id uuid references auth.users(id) on delete set null,
  relationship_id uuid references public.coach_athlete_relationships(id) on delete set null,
  event_type text not null,
  resource_type text,
  resource_id uuid,
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz not null default now()
);
create index if not exists ix_audit_relationship_timeline
  on public.coach_athlete_audit_events(relationship_id, created_at desc);

create table if not exists public.operation_idempotency (
  actor_user_id uuid not null references auth.users(id) on delete cascade,
  operation text not null,
  idempotency_key text not null check (length(btrim(idempotency_key)) > 0),
  request_hash bytea not null check (octet_length(request_hash) = 32),
  response_payload jsonb check (response_payload is null or jsonb_typeof(response_payload) = 'object'),
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  primary key (actor_user_id, operation, idempotency_key)
);

create table if not exists public.notification_outbox (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null,
  channel text not null check (channel in ('email','in_app')),
  recipient text not null,
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  status text not null default 'pending' check (status in ('pending','processing','sent','failed')),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  next_attempt_at timestamptz not null default now(),
  last_error_code text,
  claimed_by text,
  lease_token uuid,
  lease_expires_at timestamptz,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  unique (event_id, channel, recipient),
  check ((status = 'processing' and claimed_by is not null and lease_token is not null and lease_expires_at is not null) or
         (status <> 'processing' and claimed_by is null and lease_token is null and lease_expires_at is null))
);
create index if not exists ix_outbox_dispatch
  on public.notification_outbox(status, next_attempt_at, created_at)
  where status in ('pending','failed');

create index if not exists ix_outbox_expired_lease
  on public.notification_outbox(lease_expires_at)
  where status = 'processing';

commit;


-- ADDITIONAL INTEGRITY NOTES:
-- 1. Relationship invitation FK is composite across invitation, Coach, AthleteProfile and mapping.
-- 2. RIR is intentionally omitted: approved execution baseline includes actual RPE only.
-- 3. Block history uses a surrogate ID; the partial unique index allows one active block
--    per AthleteProfile/Coach pair while retaining multiple block/unblock cycles.
-- 4. Child execution rows intentionally have no client-writable FK path. All child writes
--    must go through RPCs that lock the parent execution and verify relationship ownership.

-- REVIEW GATES (not encoded by table DDL alone):
-- A. No-self relationship: RPC compares coach_user_id to athlete_profiles.user_id.
-- B. Verify Customer ownership in coach_entities before creating mapping/invitation.
-- C. Invitation recipient_email/message/token_hash and publication snapshot immutable.
-- D. Revisions and audit append-only; direct authenticated writes revoked.
-- E. RLS on every table; critical mutations only through narrowly scoped RPCs.
-- F. Invitation create/accept serialize by normalized recipient-email key; acceptance
--    additionally serializes by Auth-user/profile key. Create expires stale Pending rows
--    for the Coach/Customer context; acceptance validates verified Auth email, activates
--    one relationship and invalidates the same-normalized-email Pending group atomically.
--    competing Pending invitations in the same transaction.
-- G. Revocation freezes in-progress executions in the same transaction.
-- H. Withdrawal blocks new starts; an existing InProgress execution may continue while the relationship remains Active. Relationship revocation freezes it.
-- I. RIR is excluded; actual RPE is optional and constrained to 0..10 in half-point increments.
-- J. Add cross-table child ownership checks through RPC/RLS; do not grant direct writes.
-- K. Outbox Processing rows are leased with claimed_by, lease_token and lease_expires_at;
--    expired leases are reclaimable and acknowledgements require the current lease token.

-- REFINEMENT ALIGNMENT:
-- Publication lifecycle: Published -> Superseded when a newer version is published,
-- or Published -> Withdrawn by Coach action. Both terminal states block new execution
-- starts. Existing InProgress executions remain bound to their snapshot and may continue
-- after withdrawal/supersession while the relationship is Active.
-- Execution lifecycle remains InProgress/Completed/Abandoned. Revocation is represented
-- by frozen_at on an InProgress execution, not by a fourth lifecycle status. The unique
-- active-execution index excludes frozen InProgress rows so a new execution can be started
-- only where the product's relationship/publication rules permit it.
-- D-03 acceptance RPC invalidates all other Pending invitations atomically; creation is
-- rejected if an Active relationship already exists for the AthleteProfile.
-- D-06: performed-set rows only; reps > 0; optional load requires kg/lb; optional RPE 0..10
-- in 0.5 increments. No rows/defaults for unperformed sets.
