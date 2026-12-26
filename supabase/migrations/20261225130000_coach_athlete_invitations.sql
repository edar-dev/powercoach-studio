-- RTI-04: Invite-first invitation persistence and terminal-state integrity.
-- Pending invitations deliberately have no AthleteProfile or mapping dependency.

CREATE TABLE public.coach_athlete_invitations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  coach_user_id uuid NOT NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  customer_id text NOT NULL,
  recipient_email text NOT NULL,
  recipient_email_normalized text
    GENERATED ALWAYS AS (lower(btrim(recipient_email))) STORED,
  token_hash bytea NOT NULL,
  status text NOT NULL DEFAULT 'pending',
  message text NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '7 days'),
  responded_at timestamptz NULL,
  revoked_at timestamptz NULL,
  expired_at timestamptz NULL,
  invalidated_at timestamptz NULL,
  invalidated_reason text NULL,
  CONSTRAINT coach_athlete_invitations_token_hash_key UNIQUE (token_hash),
  CONSTRAINT coach_athlete_invitations_token_hash_length_check
    CHECK (octet_length(token_hash) = 32),
  CONSTRAINT coach_athlete_invitations_message_length_check
    CHECK (message IS NULL OR char_length(message) <= 4000),
  CONSTRAINT coach_athlete_invitations_expiry_check
    CHECK (expires_at = created_at + interval '7 days'),
  CONSTRAINT coach_athlete_invitations_relationship_target_key
    UNIQUE (id, coach_user_id, customer_id),
  CONSTRAINT coach_athlete_invitations_status_check
    CHECK (status IN ('pending', 'accepted', 'rejected', 'revoked', 'expired', 'invalidated')),
  CONSTRAINT coach_athlete_invitations_state_timestamps_check
    CHECK (
      (status = 'pending'
        AND responded_at IS NULL AND revoked_at IS NULL AND expired_at IS NULL
        AND invalidated_at IS NULL AND invalidated_reason IS NULL)
      OR
      (status IN ('accepted', 'rejected')
        AND responded_at IS NOT NULL AND revoked_at IS NULL AND expired_at IS NULL
        AND invalidated_at IS NULL AND invalidated_reason IS NULL)
      OR
      (status = 'revoked'
        AND responded_at IS NULL AND revoked_at IS NOT NULL AND expired_at IS NULL
        AND invalidated_at IS NULL AND invalidated_reason IS NULL)
      OR
      (status = 'expired'
        AND responded_at IS NULL AND revoked_at IS NULL AND expired_at IS NOT NULL
        AND invalidated_at IS NULL AND invalidated_reason IS NULL)
      OR
      (status = 'invalidated'
        AND responded_at IS NULL AND revoked_at IS NULL AND expired_at IS NULL
        AND invalidated_at IS NOT NULL
        AND invalidated_reason IN ('customer_unavailable', 'active_relationship_exists', 'coach_blocked'))
    )
);

CREATE UNIQUE INDEX coach_athlete_invitations_one_pending_per_coach_customer_idx
  ON public.coach_athlete_invitations (coach_user_id, customer_id)
  WHERE status = 'pending';

CREATE INDEX coach_athlete_invitations_recipient_status_expiry_idx
  ON public.coach_athlete_invitations
    (recipient_email_normalized, status, expires_at, id);

CREATE INDEX coach_athlete_invitations_coach_created_idx
  ON public.coach_athlete_invitations (coach_user_id, created_at DESC, id DESC);

COMMENT ON TABLE public.coach_athlete_invitations IS
  'Invite-first lifecycle. Pending rows preserve Coach/Customer/recipient context and never reference an AthleteProfile or mapping.';

CREATE FUNCTION public.guard_coach_athlete_invitation_update()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.coach_user_id IS DISTINCT FROM OLD.coach_user_id
     OR NEW.customer_id IS DISTINCT FROM OLD.customer_id
     OR NEW.recipient_email IS DISTINCT FROM OLD.recipient_email
     OR NEW.token_hash IS DISTINCT FROM OLD.token_hash
     OR NEW.message IS DISTINCT FROM OLD.message
     OR NEW.created_at IS DISTINCT FROM OLD.created_at
     OR NEW.expires_at IS DISTINCT FROM OLD.expires_at THEN
    RAISE EXCEPTION 'invitation_identity_immutable' USING ERRCODE = '23514';
  END IF;

  IF OLD.status <> 'pending' THEN
    RAISE EXCEPTION 'invitation_terminal_state_immutable' USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'pending' THEN
    RAISE EXCEPTION 'invitation_pending_update_not_allowed' USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END
$function$;

CREATE TRIGGER coach_athlete_invitations_immutable_fields
BEFORE UPDATE ON public.coach_athlete_invitations
FOR EACH ROW
EXECUTE FUNCTION public.guard_coach_athlete_invitation_update();

ALTER TABLE public.coach_athlete_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coach_athlete_invitations FORCE ROW LEVEL SECURITY;

CREATE POLICY coach_athlete_invitations_function_owner_all
  ON public.coach_athlete_invitations FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);

REVOKE ALL ON public.coach_athlete_invitations FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coach_athlete_invitations
  TO coach_athlete_owner;

REVOKE ALL ON FUNCTION public.guard_coach_athlete_invitation_update()
  FROM PUBLIC, anon, authenticated, coach_athlete_owner;
