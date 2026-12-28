-- RTI-05: Relationship provenance and isolated transactional support tables.
-- These tables do not reuse the existing Critical RLS audit/idempotency tables.

CREATE TABLE public.coach_athlete_relationships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  coach_user_id uuid NOT NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  customer_id text NOT NULL,
  athlete_profile_id uuid NOT NULL
    REFERENCES public.athlete_profiles(id) ON DELETE RESTRICT,
  mapping_id uuid NOT NULL,
  invitation_id uuid NOT NULL,
  status text NOT NULL DEFAULT 'active',
  activated_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz NULL,
  revoked_by uuid NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT coach_athlete_relationships_mapping_fk
    FOREIGN KEY (mapping_id, coach_user_id, customer_id, athlete_profile_id)
    REFERENCES public.coach_customer_athlete_mappings
      (id, coach_user_id, customer_id, athlete_profile_id)
    ON DELETE RESTRICT,
  CONSTRAINT coach_athlete_relationships_invitation_fk
    FOREIGN KEY (invitation_id, coach_user_id, customer_id)
    REFERENCES public.coach_athlete_invitations
      (id, coach_user_id, customer_id)
    ON DELETE RESTRICT,
  CONSTRAINT coach_athlete_relationships_invitation_key UNIQUE (invitation_id),
  CONSTRAINT coach_athlete_relationships_status_check
    CHECK (status IN ('active', 'revoked')),
  CONSTRAINT coach_athlete_relationships_revocation_check
    CHECK (
      (status = 'active' AND revoked_at IS NULL AND revoked_by IS NULL)
      OR
      (status = 'revoked' AND revoked_at IS NOT NULL AND revoked_by IS NOT NULL)
    )
);

CREATE UNIQUE INDEX coach_athlete_relationships_one_active_per_athlete_idx
  ON public.coach_athlete_relationships (athlete_profile_id)
  WHERE status = 'active';

CREATE INDEX coach_athlete_relationships_coach_created_idx
  ON public.coach_athlete_relationships (coach_user_id, created_at DESC, id DESC);

COMMENT ON TABLE public.coach_athlete_relationships IS
  'Accepted Coach/Athlete relationship generations with composite mapping and invitation provenance.';

CREATE TABLE public.coach_athlete_audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id uuid NOT NULL UNIQUE,
  actor_user_id uuid NULL,
  event_type text NOT NULL,
  resource_type text NOT NULL,
  resource_id uuid NULL,
  outcome text NOT NULL,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT coach_athlete_audit_events_metadata_object_check
    CHECK (jsonb_typeof(metadata) = 'object')
);

COMMENT ON TABLE public.coach_athlete_audit_events IS
  'Append-only, non-sensitive Coach/Athlete audit trail; no token, email or Customer payload.';

CREATE TABLE public.operation_idempotency (
  actor_user_id uuid NOT NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  operation text NOT NULL,
  idempotency_key text NOT NULL,
  request_hash bytea NOT NULL,
  result_code text NULL,
  resource_id uuid NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz NULL,
  CONSTRAINT operation_idempotency_pk
    PRIMARY KEY (actor_user_id, operation, idempotency_key),
  CONSTRAINT operation_idempotency_request_hash_length_check
    CHECK (octet_length(request_hash) = 32),
  CONSTRAINT operation_idempotency_key_length_check
    CHECK (char_length(idempotency_key) BETWEEN 1 AND 200),
  CONSTRAINT operation_idempotency_completion_check
    CHECK (
      (completed_at IS NULL AND result_code IS NULL)
      OR
      (completed_at IS NOT NULL AND result_code IS NOT NULL)
    )
);

COMMENT ON TABLE public.operation_idempotency IS
  'Minimal operation receipts. No raw tokens or arbitrary response payloads are persisted.';

CREATE TABLE public.notification_outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id uuid NOT NULL,
  channel text NOT NULL,
  resource_type text NOT NULL,
  resource_id uuid NOT NULL,
  template_key text NOT NULL,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  secret_payload_ciphertext bytea NULL,
  secret_key_version text NULL,
  status text NOT NULL DEFAULT 'pending',
  attempt_count integer NOT NULL DEFAULT 0,
  next_attempt_at timestamptz NULL,
  claimed_by text NULL,
  lease_token uuid NULL,
  lease_expires_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz NULL,
  last_error_code text NULL,
  CONSTRAINT notification_outbox_event_channel_resource_key
    UNIQUE (event_id, channel, resource_type, resource_id),
  CONSTRAINT notification_outbox_payload_object_check
    CHECK (jsonb_typeof(payload) = 'object'),
  CONSTRAINT notification_outbox_attempt_count_check
    CHECK (attempt_count >= 0),
  CONSTRAINT notification_outbox_secret_pair_check
    CHECK (
      (secret_payload_ciphertext IS NULL AND secret_key_version IS NULL)
      OR
      (secret_payload_ciphertext IS NOT NULL AND secret_key_version IS NOT NULL)
    ),
  CONSTRAINT notification_outbox_status_check
    CHECK (status IN ('pending', 'claimed', 'sent', 'cancelled')),
  CONSTRAINT notification_outbox_lease_check
    CHECK (
      (status = 'claimed' AND claimed_by IS NOT NULL
        AND lease_token IS NOT NULL AND lease_expires_at IS NOT NULL)
      OR
      (status <> 'claimed' AND claimed_by IS NULL
        AND lease_token IS NULL AND lease_expires_at IS NULL)
    ),
  CONSTRAINT notification_outbox_sent_check
    CHECK ((status = 'sent' AND sent_at IS NOT NULL) OR
           (status <> 'sent' AND sent_at IS NULL))
);

CREATE INDEX notification_outbox_pending_due_idx
  ON public.notification_outbox (next_attempt_at, created_at, id)
  WHERE status = 'pending';

COMMENT ON TABLE public.notification_outbox IS
  'Server-only delivery intents. Recipient is resolved from the invitation; token material is encrypted ciphertext only.';

-- All lifecycle and support tables are inaccessible directly to client roles.
-- The dedicated non-login role is the only table access path for SECURITY DEFINER RPCs.
ALTER TABLE public.coach_athlete_relationships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coach_athlete_relationships FORCE ROW LEVEL SECURITY;
ALTER TABLE public.coach_athlete_audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coach_athlete_audit_events FORCE ROW LEVEL SECURITY;
ALTER TABLE public.operation_idempotency ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.operation_idempotency FORCE ROW LEVEL SECURITY;
ALTER TABLE public.notification_outbox ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_outbox FORCE ROW LEVEL SECURITY;

CREATE POLICY coach_athlete_relationships_function_owner_all
  ON public.coach_athlete_relationships FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);
CREATE POLICY coach_athlete_audit_events_function_owner_all
  ON public.coach_athlete_audit_events FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);
CREATE POLICY operation_idempotency_function_owner_all
  ON public.operation_idempotency FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);
CREATE POLICY notification_outbox_function_owner_all
  ON public.notification_outbox FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);

REVOKE ALL ON public.coach_athlete_relationships,
  public.coach_athlete_audit_events,
  public.operation_idempotency,
  public.notification_outbox
FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.coach_athlete_relationships,
  public.operation_idempotency, public.notification_outbox
TO coach_athlete_owner;
GRANT SELECT, INSERT ON public.coach_athlete_audit_events
TO coach_athlete_owner;
