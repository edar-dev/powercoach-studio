-- CA-09: in-app notification delivery for the Coach-Athlete invitation lifecycle.
-- Additive. Earlier migrations are not rewritten. Contract:
-- docs/coach-athlete-ca09-implementation-contract.md
--
-- Role model
--   coach_athlete_owner   existing owner: lifecycle producers and recipient RPCs.
--   coach_athlete_worker  new NOLOGIN NOBYPASSRLS owner of every function the
--                         server credential can call. It cannot read invitations,
--                         relationships, Auth users or delivery ciphertext.
-- No scheduler is created here. Production activation is a separate decision.

DO $role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'coach_athlete_worker') THEN
    CREATE ROLE coach_athlete_worker NOLOGIN NOBYPASSRLS;
  END IF;
END
$role$;

ALTER ROLE coach_athlete_worker NOLOGIN NOBYPASSRLS;

-- ---------------------------------------------------------------------------
-- Outbox: explicit terminal failure, bound recipient and worker access paths
-- ---------------------------------------------------------------------------

-- recipient_user_id binds an athlete event to the Auth identity that was verified
-- at the business transition. Delivery re-resolves the identity and requires the
-- same value, so a later owner of the address never receives an older event.
-- It has no FK: like resource_id it is an opaque server-only identifier.
ALTER TABLE public.notification_outbox
  ADD COLUMN recipient_user_id uuid NULL,
  ADD COLUMN failed_at timestamptz NULL;

ALTER TABLE public.notification_outbox
  DROP CONSTRAINT notification_outbox_status_check;
ALTER TABLE public.notification_outbox
  ADD CONSTRAINT notification_outbox_status_check
    CHECK (status IN ('pending', 'claimed', 'sent', 'cancelled', 'failed')),
  ADD CONSTRAINT notification_outbox_failed_check
    CHECK (
      (status = 'failed' AND failed_at IS NOT NULL AND last_error_code IS NOT NULL)
      OR
      (status <> 'failed' AND failed_at IS NULL)
    );

COMMENT ON COLUMN public.notification_outbox.recipient_user_id IS
  'Server-only Auth identity bound at the business transition for athlete in-app events; NULL otherwise.';
COMMENT ON COLUMN public.notification_outbox.failed_at IS
  'Terminal delivery failure time. A failure is never represented as cancelled.';

CREATE INDEX notification_outbox_worker_due_idx
  ON public.notification_outbox ((COALESCE(next_attempt_at, created_at)), created_at, id)
  WHERE status = 'pending' AND channel <> 'email';

CREATE INDEX notification_outbox_claimed_lease_idx
  ON public.notification_outbox (lease_expires_at, id)
  WHERE status = 'claimed';

CREATE INDEX notification_outbox_resource_idx
  ON public.notification_outbox (resource_type, resource_id);

CREATE INDEX coach_athlete_invitations_pending_expiry_idx
  ON public.coach_athlete_invitations (expires_at, id)
  WHERE status = 'pending';

-- The worker sees no email-channel row and no ciphertext column.
CREATE POLICY notification_outbox_worker_select
  ON public.notification_outbox FOR SELECT TO coach_athlete_worker
  USING (channel <> 'email');
CREATE POLICY notification_outbox_worker_update
  ON public.notification_outbox FOR UPDATE TO coach_athlete_worker
  USING (channel <> 'email') WITH CHECK (channel <> 'email');

GRANT SELECT (id, event_id, channel, resource_type, resource_id, template_key, payload,
              status, attempt_count, next_attempt_at, claimed_by, lease_token,
              lease_expires_at, created_at, sent_at, failed_at, last_error_code,
              recipient_user_id)
  ON public.notification_outbox TO coach_athlete_worker;
GRANT UPDATE (status, attempt_count, next_attempt_at, claimed_by, lease_token,
              lease_expires_at, sent_at, failed_at, last_error_code)
  ON public.notification_outbox TO coach_athlete_worker;

-- Supabase default privileges gave service_role full table access. The server
-- credential must reach the outbox only through the worker RPCs below.
REVOKE ALL ON public.notification_outbox FROM service_role;

-- ---------------------------------------------------------------------------
-- Persistent recipient inbox
-- ---------------------------------------------------------------------------

CREATE TABLE public.in_app_notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_user_id uuid NOT NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  event_id uuid NOT NULL,
  template_key text NOT NULL,
  template_version integer NOT NULL,
  resource_type text NOT NULL,
  resource_id uuid NOT NULL,
  presentation jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz NULL,
  CONSTRAINT in_app_notifications_recipient_event_key
    UNIQUE (recipient_user_id, event_id),
  CONSTRAINT in_app_notifications_template_version_check
    CHECK (template_version > 0),
  CONSTRAINT in_app_notifications_resource_type_check
    CHECK (resource_type IN ('invitation', 'relationship')),
  CONSTRAINT in_app_notifications_presentation_object_check
    CHECK (jsonb_typeof(presentation) = 'object')
);

CREATE INDEX in_app_notifications_recipient_created_idx
  ON public.in_app_notifications (recipient_user_id, created_at DESC, id DESC);

COMMENT ON TABLE public.in_app_notifications IS
  'Recipient inbox. Rows are non-authoritative pointers and never grant access. Retention is governed by D-05; no TTL or purge.';

ALTER TABLE public.in_app_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.in_app_notifications FORCE ROW LEVEL SECURITY;

-- Recipient isolation also binds the RPC owner, not only the RPC predicates.
CREATE POLICY in_app_notifications_recipient_select
  ON public.in_app_notifications FOR SELECT TO coach_athlete_owner
  USING (recipient_user_id = (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a));
CREATE POLICY in_app_notifications_recipient_mark_read
  ON public.in_app_notifications FOR UPDATE TO coach_athlete_owner
  USING (recipient_user_id = (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a))
  WITH CHECK (recipient_user_id = (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a));
CREATE POLICY in_app_notifications_worker_insert
  ON public.in_app_notifications FOR INSERT TO coach_athlete_worker
  WITH CHECK (true);
CREATE POLICY in_app_notifications_worker_dedup_select
  ON public.in_app_notifications FOR SELECT TO coach_athlete_worker
  USING (true);

REVOKE ALL ON public.in_app_notifications
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.in_app_notifications TO coach_athlete_owner;
GRANT UPDATE (read_at) ON public.in_app_notifications TO coach_athlete_owner;
GRANT INSERT (recipient_user_id, event_id, template_key, template_version,
              resource_type, resource_id, presentation)
  ON public.in_app_notifications TO coach_athlete_worker;
GRANT SELECT (id, recipient_user_id, event_id)
  ON public.in_app_notifications TO coach_athlete_worker;

-- ---------------------------------------------------------------------------
-- Verified Auth identity association
-- ---------------------------------------------------------------------------

-- Returns an identity only when exactly one verified, non-deleted Auth user has the
-- normalized address. Absent, unverified and ambiguous all return NULL, and no
-- caller-visible result ever carries the outcome.
CREATE FUNCTION public.coach_athlete_resolve_verified_auth_user(p_email_normalized text)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT CASE WHEN count(*) = 1 THEN (array_agg(u.id))[1] END
  FROM auth.users AS u
  WHERE p_email_normalized IS NOT NULL
    AND p_email_normalized <> ''
    AND lower(btrim(u.email)) = p_email_normalized
    AND u.email_confirmed_at IS NOT NULL
    AND u.deleted_at IS NULL
$function$;

ALTER FUNCTION public.coach_athlete_resolve_verified_auth_user(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.coach_athlete_resolve_verified_auth_user(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_resolve_verified_auth_user(text)
  TO coach_athlete_owner;

-- ---------------------------------------------------------------------------
-- Transactional producer
-- ---------------------------------------------------------------------------

-- One producer for created, rejected, expired and revoked. Expiry is materialized by
-- six commands and the sweep; binding the event to the state transition makes every
-- path emit exactly one event in the same transaction. Acceptance keeps its producer
-- in accept_coach_athlete_invitation because its resource is the relationship.
CREATE FUNCTION public.emit_coach_athlete_invitation_in_app_event()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_template text;
  v_recipient uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_template := 'coach_athlete_invitation_created';
  ELSE
    -- An undelivered "created" notice is obsolete once the invitation is terminal.
    UPDATE public.notification_outbox
    SET status = 'cancelled',
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE resource_type = 'invitation'
      AND resource_id = NEW.id
      AND channel = 'in_app'
      AND template_key = 'coach_athlete_invitation_created'
      AND status IN ('pending', 'claimed');

    v_template := CASE NEW.status
      WHEN 'rejected' THEN 'coach_athlete_invitation_rejected'
      WHEN 'expired' THEN 'coach_athlete_invitation_expired'
      WHEN 'revoked' THEN 'coach_athlete_invitation_revoked'
    END;
    IF v_template IS NULL THEN
      RETURN NULL;
    END IF;
  END IF;

  IF v_template IN ('coach_athlete_invitation_created', 'coach_athlete_invitation_revoked') THEN
    v_recipient := public.coach_athlete_resolve_verified_auth_user(NEW.recipient_email_normalized);
    IF v_recipient IS NULL THEN
      RETURN NULL;
    END IF;
  END IF;

  INSERT INTO public.notification_outbox (
    event_id, channel, resource_type, resource_id, template_key, payload, recipient_user_id
  )
  VALUES (
    gen_random_uuid(), 'in_app', 'invitation', NEW.id, v_template,
    jsonb_build_object('invitation_id', NEW.id), v_recipient
  );
  RETURN NULL;
END
$function$;

REVOKE ALL ON FUNCTION public.emit_coach_athlete_invitation_in_app_event()
  FROM PUBLIC, anon, authenticated, service_role, coach_athlete_owner, coach_athlete_worker;

CREATE TRIGGER coach_athlete_invitations_created_event
AFTER INSERT ON public.coach_athlete_invitations
FOR EACH ROW
WHEN (NEW.status = 'pending')
EXECUTE FUNCTION public.emit_coach_athlete_invitation_in_app_event();

CREATE TRIGGER coach_athlete_invitations_terminal_event
AFTER UPDATE OF status ON public.coach_athlete_invitations
FOR EACH ROW
WHEN (OLD.status = 'pending' AND NEW.status <> 'pending')
EXECUTE FUNCTION public.emit_coach_athlete_invitation_in_app_event();

GRANT CREATE ON SCHEMA public TO coach_athlete_owner, coach_athlete_worker;
-- Temporary SET ROLE authority for ownership transfer and ACL normalization.
GRANT coach_athlete_owner TO CURRENT_USER WITH SET TRUE;
GRANT coach_athlete_worker TO CURRENT_USER WITH SET TRUE;

-- Rejection routed to the Coach in-app (R-71). The only change from
-- 20261225160000 is the removal of the former email-channel rejection intent.
SET ROLE coach_athlete_owner;
CREATE OR REPLACE FUNCTION public.reject_coach_athlete_invitation(
  p_invitation_id uuid,
  p_idempotency_key text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor uuid := (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a);
  v_email text;
  v_confirmed_at timestamptz;
  v_invite record;
  v_idem record;
  v_request_hash bytea;
  v_result_code text;
BEGIN
  SELECT i.recipient_email_normalized INTO v_email
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_invitation_id;

  IF v_actor IS NULL OR v_email IS NULL THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('coach-athlete:recipient-email:' || v_email, 0));
  PERFORM pg_advisory_xact_lock(hashtextextended('coach-athlete:auth-user:' || v_actor::text, 0));

  SELECT i.* INTO v_invite
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_invitation_id
  FOR UPDATE;

  SELECT a.email, a.email_confirmed_at
    INTO v_email, v_confirmed_at
  FROM public.coach_athlete_auth_context() AS a;

  IF v_invite.id IS NULL OR v_confirmed_at IS NULL
     OR lower(btrim(v_email)) <> v_invite.recipient_email_normalized THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  v_request_hash := pg_catalog.sha256(
    convert_to(jsonb_build_object('invitation_id', p_invitation_id)::text, 'UTF8')
  );
  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'reject_coach_athlete_invitation', p_idempotency_key, v_request_hash
  );

  IF v_idem.conflict THEN
    RETURN jsonb_build_object('code', 'idempotency_conflict');
  ELSIF v_idem.replayed THEN
    RETURN jsonb_build_object('code', v_idem.result_code, 'invitation_id', v_idem.resource_id, 'replayed', true);
  END IF;

  IF v_invite.status <> 'pending' THEN
    v_result_code := 'invitation_unavailable';
  ELSIF v_invite.expires_at <= now() THEN
    UPDATE public.coach_athlete_invitations
    SET status = 'expired', expired_at = now()
    WHERE id = p_invitation_id;
    v_result_code := 'invitation_expired';
  ELSE
    UPDATE public.coach_athlete_invitations
    SET status = 'rejected', responded_at = now()
    WHERE id = p_invitation_id;
    -- The invitation lifecycle trigger stores the Coach in-app intent.
    v_result_code := 'rejected';
  END IF;

  UPDATE public.notification_outbox
  SET secret_payload_ciphertext = NULL,
      secret_key_version = NULL,
      status = CASE WHEN status IN ('pending', 'claimed') THEN 'cancelled' ELSE status END,
      claimed_by = NULL,
      lease_token = NULL,
      lease_expires_at = NULL
  WHERE resource_type = 'invitation' AND resource_id = p_invitation_id
    AND secret_payload_ciphertext IS NOT NULL;

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'invitation_rejection', 'invitation',
    p_invitation_id, v_result_code, '{}'::jsonb
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'reject_coach_athlete_invitation', p_idempotency_key,
    v_result_code, p_invitation_id
  );

  RETURN jsonb_build_object('code', v_result_code, 'invitation_id', p_invitation_id);
END
$function$;
RESET ROLE;

-- Deterministic expiry transition. Locks follow the documented global order
-- (recipient email, then invitation), but never wait: a busy invitation is left to
-- the running command or the next sweep.
CREATE FUNCTION public.coach_athlete_expire_due_invitations(p_limit integer)
RETURNS integer
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_due record;
  v_expired integer := 0;
BEGIN
  FOR v_due IN
    SELECT i.id, i.recipient_email_normalized
    FROM public.coach_athlete_invitations AS i
    WHERE i.status = 'pending' AND i.expires_at <= now()
    ORDER BY i.expires_at, i.id
    LIMIT greatest(COALESCE(p_limit, 0), 0)
  LOOP
    CONTINUE WHEN NOT pg_try_advisory_xact_lock(
      hashtextextended('coach-athlete:recipient-email:' || v_due.recipient_email_normalized, 0)
    );

    PERFORM 1
    FROM public.coach_athlete_invitations AS i
    WHERE i.id = v_due.id AND i.status = 'pending' AND i.expires_at <= now()
    FOR UPDATE SKIP LOCKED;
    CONTINUE WHEN NOT FOUND;

    UPDATE public.coach_athlete_invitations
    SET status = 'expired', expired_at = now()
    WHERE id = v_due.id;

    UPDATE public.notification_outbox
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN status IN ('pending', 'claimed') THEN 'cancelled' ELSE status END,
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE resource_type = 'invitation' AND resource_id = v_due.id
      AND secret_payload_ciphertext IS NOT NULL;

    INSERT INTO public.coach_athlete_audit_events (
      event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
    )
    VALUES (
      gen_random_uuid(), NULL, 'invitation_expired', 'invitation',
      v_due.id, 'expired', '{"source": "expiry_sweep"}'::jsonb
    );

    v_expired := v_expired + 1;
  END LOOP;
  RETURN v_expired;
END
$function$;

-- Loads the authoritative resource for one event and derives its recipient. This is
-- the worker's only view of invitations, relationships and Auth identities.
CREATE FUNCTION public.coach_athlete_resolve_notification_recipient(
  p_template_key text,
  p_resource_id uuid,
  p_bound_recipient uuid
)
RETURNS TABLE (error_code text, recipient_user_id uuid)
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_invite record;
  v_relationship record;
  v_recipient uuid;
  v_expected_status text;
BEGIN
  IF p_template_key = 'coach_athlete_invitation_accepted' THEN
    SELECT r.coach_user_id, r.status, i.coach_user_id AS invitation_coach, i.status AS invitation_status
      INTO v_relationship
    FROM public.coach_athlete_relationships AS r
    JOIN public.coach_athlete_invitations AS i ON i.id = r.invitation_id
    WHERE r.id = p_resource_id;

    IF NOT FOUND THEN
      RETURN QUERY SELECT 'resource_not_found'::text, NULL::uuid;
    ELSIF v_relationship.status <> 'active'
       OR v_relationship.invitation_status <> 'accepted'
       OR v_relationship.invitation_coach <> v_relationship.coach_user_id THEN
      -- A former Coach receives no notification after revocation (R-71).
      RETURN QUERY SELECT 'resource_state_mismatch'::text, NULL::uuid;
    ELSE
      RETURN QUERY SELECT NULL::text, v_relationship.coach_user_id;
    END IF;
    RETURN;
  END IF;

  v_expected_status := CASE p_template_key
    WHEN 'coach_athlete_invitation_created' THEN 'pending'
    WHEN 'coach_athlete_invitation_rejected' THEN 'rejected'
    WHEN 'coach_athlete_invitation_expired' THEN 'expired'
    WHEN 'coach_athlete_invitation_revoked' THEN 'revoked'
  END;
  IF v_expected_status IS NULL THEN
    RETURN QUERY SELECT 'unsupported_template'::text, NULL::uuid;
    RETURN;
  END IF;

  SELECT i.coach_user_id, i.status, i.expires_at, i.recipient_email_normalized
    INTO v_invite
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_resource_id;

  IF NOT FOUND THEN
    RETURN QUERY SELECT 'resource_not_found'::text, NULL::uuid;
    RETURN;
  END IF;
  IF v_invite.status <> v_expected_status
     OR (v_expected_status = 'pending' AND v_invite.expires_at <= clock_timestamp()) THEN
    RETURN QUERY SELECT 'resource_state_mismatch'::text, NULL::uuid;
    RETURN;
  END IF;

  IF p_template_key IN ('coach_athlete_invitation_rejected', 'coach_athlete_invitation_expired') THEN
    RETURN QUERY SELECT NULL::text, v_invite.coach_user_id;
    RETURN;
  END IF;

  v_recipient := public.coach_athlete_resolve_verified_auth_user(v_invite.recipient_email_normalized);
  IF v_recipient IS NULL OR v_recipient IS DISTINCT FROM p_bound_recipient THEN
    RETURN QUERY SELECT 'recipient_unresolved'::text, NULL::uuid;
    RETURN;
  END IF;
  RETURN QUERY SELECT NULL::text, v_recipient;
END
$function$;

-- ---------------------------------------------------------------------------
-- Worker policy, registry and narrow RPCs (owner: coach_athlete_worker)
-- ---------------------------------------------------------------------------

-- Approved operational baseline (contract section 12, 2026-12-28). Changing a value
-- needs a new Project Owner decision and a new migration.
CREATE FUNCTION public.coach_athlete_notification_policy()
RETURNS TABLE (
  max_attempts integer,
  initial_backoff interval,
  max_backoff interval,
  lease_duration interval,
  batch_size integer
)
LANGUAGE sql
IMMUTABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  SELECT 5, interval '30 seconds', interval '15 minutes', interval '60 seconds', 25
$function$;

-- Equal jitter. For failed attempt n >= 1 and a uniform sample u in [0, 1]:
--   d(n)     = min(max_backoff, initial_backoff * 2^(n-1))
--   delay(n) = d(n)/2 + u * d(n)/2
-- so d(n)/2 <= delay(n) <= d(n) <= max_backoff.
CREATE FUNCTION public.coach_athlete_notification_backoff(p_attempt integer, p_sample double precision)
RETURNS interval
LANGUAGE plpgsql
IMMUTABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_initial interval;
  v_max interval;
  v_delay interval;
BEGIN
  IF p_attempt IS NULL OR p_attempt < 1
     OR p_sample IS NULL OR NOT (p_sample >= 0 AND p_sample <= 1) THEN
    RAISE EXCEPTION 'invalid_backoff_input' USING ERRCODE = '22023';
  END IF;
  SELECT p.initial_backoff, p.max_backoff INTO v_initial, v_max
  FROM public.coach_athlete_notification_policy() AS p;
  -- The exponent is bounded so that a large attempt number cannot overflow.
  v_delay := least(v_max, v_initial * power(2, least(p_attempt - 1, 20)));
  RETURN v_delay / 2 + (v_delay / 2) * p_sample;
END
$function$;

-- Versioned allowlist. Presentation is constant per template, so no event data can
-- reach the inbox through it. Localized copy belongs to CA-31.
CREATE FUNCTION public.coach_athlete_notification_templates()
RETURNS TABLE (
  template_key text,
  template_version integer,
  channel text,
  resource_type text,
  payload_key text,
  presentation jsonb
)
LANGUAGE sql
IMMUTABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  VALUES
    ('coach_athlete_invitation_created', 1, 'in_app', 'invitation', 'invitation_id',
     '{"category": "coach_athlete_invitation", "action": "created"}'::jsonb),
    ('coach_athlete_invitation_accepted', 1, 'in_app', 'relationship', 'relationship_id',
     '{"category": "coach_athlete_invitation", "action": "accepted"}'::jsonb),
    ('coach_athlete_invitation_rejected', 1, 'in_app', 'invitation', 'invitation_id',
     '{"category": "coach_athlete_invitation", "action": "rejected"}'::jsonb),
    ('coach_athlete_invitation_expired', 1, 'in_app', 'invitation', 'invitation_id',
     '{"category": "coach_athlete_invitation", "action": "expired"}'::jsonb),
    ('coach_athlete_invitation_revoked', 1, 'in_app', 'invitation', 'invitation_id',
     '{"category": "coach_athlete_invitation", "action": "revoked"}'::jsonb)
$function$;

-- Safe error taxonomy. Unknown codes return NULL and are refused.
CREATE FUNCTION public.coach_athlete_notification_error_class(p_code text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  SELECT CASE
    WHEN p_code IN ('unsupported_channel', 'unsupported_template', 'unsupported_resource_type',
                    'invalid_payload', 'resource_not_found', 'resource_state_mismatch',
                    'recipient_unresolved') THEN 'permanent'
    WHEN p_code = 'delivery_error' THEN 'transient'
  END
$function$;

-- Locks one row and classifies the caller's lease. clock_timestamp() is read after the
-- row lock: now() would still be the transaction start after a long lock wait and
-- could accept a lease that has already expired.
CREATE FUNCTION public.coach_athlete_lock_notification_lease(p_outbox_id uuid, p_lease_token uuid)
RETURNS text
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_row record;
BEGIN
  SELECT o.status, o.lease_token, o.lease_expires_at
    INTO v_row
  FROM public.notification_outbox AS o
  WHERE o.id = p_outbox_id
  FOR UPDATE;

  IF v_row.status = 'cancelled' THEN
    RETURN 'cancelled';
  END IF;
  IF v_row.status = 'claimed'
     AND v_row.lease_token = p_lease_token
     AND v_row.lease_expires_at > clock_timestamp() THEN
    RETURN 'held';
  END IF;
  RETURN 'lease_lost';
END
$function$;

CREATE FUNCTION public.sweep_expired_coach_athlete_invitations()
RETURNS jsonb
LANGUAGE sql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT jsonb_build_object(
    'expired',
    public.coach_athlete_expire_due_invitations(
      (SELECT p.batch_size FROM public.coach_athlete_notification_policy() AS p)
    )
  )
$function$;

-- Every claim counts as one attempt, so a crash loop is bounded as well. Due rows that
-- already used every attempt become terminal here instead of being claimed again.
CREATE FUNCTION public.claim_notification_outbox(p_worker_id text, p_limit integer DEFAULT 25)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_policy record;
  v_now timestamptz := clock_timestamp();
  v_ids uuid[];
  v_exhausted integer;
  v_events jsonb;
BEGIN
  IF p_worker_id IS NULL OR p_worker_id !~ '^[A-Za-z0-9_-]{1,64}$'
     OR p_limit IS NULL OR p_limit < 1 THEN
    RAISE EXCEPTION 'invalid_claim_input' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_policy FROM public.coach_athlete_notification_policy();

  SELECT array_agg(due.id) INTO v_ids
  FROM (
    SELECT o.id
    FROM public.notification_outbox AS o
    WHERE o.channel <> 'email'
      AND (
        (o.status = 'pending' AND (o.next_attempt_at IS NULL OR o.next_attempt_at <= v_now))
        OR (o.status = 'claimed' AND o.lease_expires_at <= v_now)
      )
    ORDER BY COALESCE(o.next_attempt_at, o.created_at), o.created_at, o.id
    LIMIT least(p_limit, v_policy.batch_size)
    FOR UPDATE SKIP LOCKED
  ) AS due;

  UPDATE public.notification_outbox
  SET status = 'failed', failed_at = v_now, last_error_code = 'attempts_exhausted',
      next_attempt_at = NULL,
      claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
  WHERE id = ANY (v_ids) AND attempt_count >= v_policy.max_attempts;
  GET DIAGNOSTICS v_exhausted = ROW_COUNT;

  WITH claimed AS (
    UPDATE public.notification_outbox
    SET status = 'claimed',
        attempt_count = attempt_count + 1,
        next_attempt_at = NULL,
        claimed_by = p_worker_id,
        lease_token = gen_random_uuid(),
        lease_expires_at = v_now + v_policy.lease_duration
    WHERE id = ANY (v_ids) AND attempt_count < v_policy.max_attempts
    RETURNING id, event_id, channel, template_key, resource_type, resource_id,
              payload, attempt_count, lease_token, lease_expires_at, created_at
  )
  SELECT COALESCE(jsonb_agg(
           jsonb_build_object(
             'outbox_id', c.id,
             'event_id', c.event_id,
             'channel', c.channel,
             'template_key', c.template_key,
             'resource_type', c.resource_type,
             'resource_id', c.resource_id,
             'payload', c.payload,
             'attempt_count', c.attempt_count,
             'lease_token', c.lease_token,
             'lease_expires_at', c.lease_expires_at
           ) ORDER BY c.created_at, c.id), '[]'::jsonb)
    INTO v_events
  FROM claimed AS c;

  RETURN jsonb_build_object('events', v_events, 'exhausted', v_exhausted);
END
$function$;

CREATE FUNCTION public.fail_notification_outbox(
  p_outbox_id uuid,
  p_lease_token uuid,
  p_error_code text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_lease text;
BEGIN
  IF public.coach_athlete_notification_error_class(p_error_code) IS DISTINCT FROM 'permanent' THEN
    RAISE EXCEPTION 'invalid_error_code' USING ERRCODE = '22023';
  END IF;
  v_lease := public.coach_athlete_lock_notification_lease(p_outbox_id, p_lease_token);
  IF v_lease <> 'held' THEN
    RETURN jsonb_build_object('outcome', v_lease);
  END IF;

  UPDATE public.notification_outbox
  SET status = 'failed', failed_at = clock_timestamp(), last_error_code = p_error_code,
      claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
  WHERE id = p_outbox_id;
  RETURN jsonb_build_object('outcome', 'failed', 'error_code', p_error_code);
END
$function$;

CREATE FUNCTION public.retry_notification_outbox(
  p_outbox_id uuid,
  p_lease_token uuid,
  p_error_code text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_lease text;
  v_attempts integer;
  v_next timestamptz;
BEGIN
  IF public.coach_athlete_notification_error_class(p_error_code) IS DISTINCT FROM 'transient' THEN
    RAISE EXCEPTION 'invalid_error_code' USING ERRCODE = '22023';
  END IF;
  v_lease := public.coach_athlete_lock_notification_lease(p_outbox_id, p_lease_token);
  IF v_lease <> 'held' THEN
    RETURN jsonb_build_object('outcome', v_lease);
  END IF;

  SELECT o.attempt_count INTO v_attempts
  FROM public.notification_outbox AS o
  WHERE o.id = p_outbox_id;

  IF v_attempts >= (SELECT p.max_attempts FROM public.coach_athlete_notification_policy() AS p) THEN
    UPDATE public.notification_outbox
    SET status = 'failed', failed_at = clock_timestamp(), last_error_code = p_error_code,
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE id = p_outbox_id;
    RETURN jsonb_build_object('outcome', 'failed', 'error_code', p_error_code);
  END IF;

  v_next := clock_timestamp() + public.coach_athlete_notification_backoff(v_attempts, random());
  UPDATE public.notification_outbox
  SET status = 'pending', next_attempt_at = v_next, last_error_code = p_error_code,
      claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
  WHERE id = p_outbox_id;
  RETURN jsonb_build_object('outcome', 'retry_scheduled', 'next_attempt_at', v_next);
END
$function$;

-- Validates, resolves, stores the inbox row and acknowledges the event in one
-- transaction. There is no separate acknowledge RPC, so an event can never be marked
-- sent without its notification.
CREATE FUNCTION public.deliver_notification_outbox(p_outbox_id uuid, p_lease_token uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_lease text;
  v_event record;
  v_template record;
  v_target record;
  v_error text;
  v_notification_id uuid;
BEGIN
  v_lease := public.coach_athlete_lock_notification_lease(p_outbox_id, p_lease_token);
  IF v_lease <> 'held' THEN
    RETURN jsonb_build_object('outcome', v_lease);
  END IF;

  SELECT o.event_id, o.channel, o.template_key, o.resource_type, o.resource_id,
         o.payload, o.recipient_user_id
    INTO v_event
  FROM public.notification_outbox AS o
  WHERE o.id = p_outbox_id;

  SELECT * INTO v_template
  FROM public.coach_athlete_notification_templates() AS t
  WHERE t.template_key = v_event.template_key;

  v_error := CASE
    WHEN v_event.channel <> 'in_app' THEN 'unsupported_channel'
    WHEN v_template.template_key IS NULL OR v_template.channel <> v_event.channel
      THEN 'unsupported_template'
    WHEN v_event.resource_type <> v_template.resource_type THEN 'unsupported_resource_type'
    -- Exact equality rejects missing, extra, malformed and mismatched values.
    WHEN v_event.payload IS DISTINCT FROM
         jsonb_build_object(v_template.payload_key, v_event.resource_id)
      THEN 'invalid_payload'
  END;

  IF v_error IS NULL THEN
    SELECT r.error_code, r.recipient_user_id INTO v_target
    FROM public.coach_athlete_resolve_notification_recipient(
      v_event.template_key, v_event.resource_id, v_event.recipient_user_id
    ) AS r;
    v_error := v_target.error_code;
  END IF;

  IF v_error IS NOT NULL THEN
    RETURN public.fail_notification_outbox(p_outbox_id, p_lease_token, v_error);
  END IF;

  INSERT INTO public.in_app_notifications (
    recipient_user_id, event_id, template_key, template_version,
    resource_type, resource_id, presentation
  )
  VALUES (
    v_target.recipient_user_id, v_event.event_id, v_template.template_key,
    v_template.template_version, v_event.resource_type, v_event.resource_id,
    v_template.presentation
  )
  ON CONFLICT (recipient_user_id, event_id) DO NOTHING
  RETURNING id INTO v_notification_id;

  UPDATE public.notification_outbox
  SET status = 'sent', sent_at = clock_timestamp(), last_error_code = NULL,
      claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
  WHERE id = p_outbox_id;

  RETURN jsonb_build_object(
    'outcome', CASE WHEN v_notification_id IS NULL THEN 'duplicate' ELSE 'delivered' END
  );
END
$function$;

-- ---------------------------------------------------------------------------
-- Recipient RPCs (owner: coach_athlete_owner)
-- ---------------------------------------------------------------------------

CREATE FUNCTION public.list_my_in_app_notifications(
  p_cursor_created_at timestamptz DEFAULT NULL,
  p_cursor_id uuid DEFAULT NULL,
  p_page_size integer DEFAULT 50
)
RETURNS TABLE (
  notification_id uuid,
  template_key text,
  template_version integer,
  resource_type text,
  resource_id uuid,
  presentation jsonb,
  created_at timestamptz,
  read_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT n.id, n.template_key, n.template_version, n.resource_type, n.resource_id,
         n.presentation, n.created_at, n.read_at
  FROM public.in_app_notifications AS n
  WHERE n.recipient_user_id = (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a)
    AND (
      (p_cursor_created_at IS NULL AND p_cursor_id IS NULL)
      OR
      (p_cursor_created_at IS NOT NULL AND p_cursor_id IS NOT NULL
       AND (n.created_at, n.id) < (p_cursor_created_at, p_cursor_id))
    )
  ORDER BY n.created_at DESC, n.id DESC
  LIMIT least(greatest(coalesce(p_page_size, 50), 1), 100)
$function$;

CREATE FUNCTION public.mark_my_in_app_notification_read(p_notification_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor uuid := (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a);
  v_read_at timestamptz;
BEGIN
  UPDATE public.in_app_notifications
  SET read_at = COALESCE(read_at, now())
  WHERE id = p_notification_id AND recipient_user_id = v_actor
  RETURNING read_at INTO v_read_at;

  IF v_read_at IS NULL THEN
    RETURN jsonb_build_object('code', 'notification_unavailable');
  END IF;
  RETURN jsonb_build_object('code', 'read', 'notification_id', p_notification_id, 'read_at', v_read_at);
END
$function$;

-- Re-runs current authorization for the referenced resource. The notification only
-- locates the resource; owning it never grants access to it.
CREATE FUNCTION public.open_my_in_app_notification(p_notification_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_actor record;
  v_notification record;
  v_resource jsonb;
BEGIN
  SELECT a.user_id, lower(btrim(a.email)) AS email, a.email_confirmed_at
    INTO v_actor
  FROM public.coach_athlete_auth_context() AS a;

  SELECT n.template_key, n.resource_type, n.resource_id
    INTO v_notification
  FROM public.in_app_notifications AS n
  WHERE n.id = p_notification_id AND n.recipient_user_id = v_actor.user_id;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('code', 'notification_unavailable');
  END IF;

  IF v_notification.template_key = 'coach_athlete_invitation_accepted' THEN
    SELECT jsonb_build_object('status', r.status) INTO v_resource
    FROM public.coach_athlete_relationships AS r
    WHERE r.id = v_notification.resource_id
      AND r.coach_user_id = v_actor.user_id
      AND r.status = 'active';
  ELSIF v_notification.template_key IN
        ('coach_athlete_invitation_rejected', 'coach_athlete_invitation_expired') THEN
    SELECT jsonb_build_object('status', i.status) INTO v_resource
    FROM public.coach_athlete_invitations AS i
    WHERE i.id = v_notification.resource_id
      AND i.coach_user_id = v_actor.user_id;
  ELSIF v_actor.email_confirmed_at IS NOT NULL
        AND v_notification.template_key = 'coach_athlete_invitation_created' THEN
    SELECT jsonb_build_object('status', i.status, 'expires_at', i.expires_at) INTO v_resource
    FROM public.coach_athlete_invitations AS i
    WHERE i.id = v_notification.resource_id
      AND i.recipient_email_normalized = v_actor.email
      AND i.status = 'pending'
      AND i.expires_at > now();
  ELSIF v_actor.email_confirmed_at IS NOT NULL
        AND v_notification.template_key = 'coach_athlete_invitation_revoked' THEN
    SELECT jsonb_build_object('status', i.status) INTO v_resource
    FROM public.coach_athlete_invitations AS i
    WHERE i.id = v_notification.resource_id
      AND i.recipient_email_normalized = v_actor.email
      AND i.status = 'revoked';
  END IF;

  IF v_resource IS NULL THEN
    RETURN jsonb_build_object('code', 'resource_unavailable', 'notification_id', p_notification_id);
  END IF;
  RETURN jsonb_build_object(
    'code', 'opened',
    'notification_id', p_notification_id,
    'resource_type', v_notification.resource_type,
    'resource_id', v_notification.resource_id,
    'resource', v_resource
  );
END
$function$;

-- ---------------------------------------------------------------------------
-- Ownership and EXECUTE boundary
-- ---------------------------------------------------------------------------

ALTER FUNCTION public.coach_athlete_expire_due_invitations(integer) OWNER TO coach_athlete_owner;
ALTER FUNCTION public.coach_athlete_resolve_notification_recipient(text, uuid, uuid) OWNER TO coach_athlete_owner;
ALTER FUNCTION public.list_my_in_app_notifications(timestamptz, uuid, integer) OWNER TO coach_athlete_owner;
ALTER FUNCTION public.mark_my_in_app_notification_read(uuid) OWNER TO coach_athlete_owner;
ALTER FUNCTION public.open_my_in_app_notification(uuid) OWNER TO coach_athlete_owner;

ALTER FUNCTION public.coach_athlete_notification_policy() OWNER TO coach_athlete_worker;
ALTER FUNCTION public.coach_athlete_notification_backoff(integer, double precision) OWNER TO coach_athlete_worker;
ALTER FUNCTION public.coach_athlete_notification_templates() OWNER TO coach_athlete_worker;
ALTER FUNCTION public.coach_athlete_notification_error_class(text) OWNER TO coach_athlete_worker;
ALTER FUNCTION public.coach_athlete_lock_notification_lease(uuid, uuid) OWNER TO coach_athlete_worker;
ALTER FUNCTION public.sweep_expired_coach_athlete_invitations() OWNER TO coach_athlete_worker;
ALTER FUNCTION public.claim_notification_outbox(text, integer) OWNER TO coach_athlete_worker;
ALTER FUNCTION public.deliver_notification_outbox(uuid, uuid) OWNER TO coach_athlete_worker;
ALTER FUNCTION public.retry_notification_outbox(uuid, uuid, text) OWNER TO coach_athlete_worker;
ALTER FUNCTION public.fail_notification_outbox(uuid, uuid, text) OWNER TO coach_athlete_worker;

SET ROLE coach_athlete_owner;
REVOKE ALL ON FUNCTION
  public.coach_athlete_expire_due_invitations(integer),
  public.coach_athlete_resolve_notification_recipient(text, uuid, uuid),
  public.list_my_in_app_notifications(timestamptz, uuid, integer),
  public.mark_my_in_app_notification_read(uuid),
  public.open_my_in_app_notification(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.coach_athlete_expire_due_invitations(integer),
  public.coach_athlete_resolve_notification_recipient(text, uuid, uuid)
  TO coach_athlete_worker;
GRANT EXECUTE ON FUNCTION
  public.list_my_in_app_notifications(timestamptz, uuid, integer),
  public.mark_my_in_app_notification_read(uuid),
  public.open_my_in_app_notification(uuid)
  TO authenticated;
RESET ROLE;

SET ROLE coach_athlete_worker;
REVOKE ALL ON FUNCTION
  public.coach_athlete_notification_policy(),
  public.coach_athlete_notification_backoff(integer, double precision),
  public.coach_athlete_notification_templates(),
  public.coach_athlete_notification_error_class(text),
  public.coach_athlete_lock_notification_lease(uuid, uuid),
  public.sweep_expired_coach_athlete_invitations(),
  public.claim_notification_outbox(text, integer),
  public.deliver_notification_outbox(uuid, uuid),
  public.retry_notification_outbox(uuid, uuid, text),
  public.fail_notification_outbox(uuid, uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.sweep_expired_coach_athlete_invitations(),
  public.claim_notification_outbox(text, integer),
  public.deliver_notification_outbox(uuid, uuid),
  public.retry_notification_outbox(uuid, uuid, text),
  public.fail_notification_outbox(uuid, uuid, text)
  TO service_role;
RESET ROLE;

REVOKE coach_athlete_owner FROM CURRENT_USER;
REVOKE coach_athlete_worker FROM CURRENT_USER;
REVOKE CREATE ON SCHEMA public FROM coach_athlete_owner, coach_athlete_worker;

-- Fail the migration, rather than a later audit, if the boundary is not effective.
DO $ca09_boundary$
DECLARE
  v_function record;
  v_role text;
BEGIN
  FOREACH v_role IN ARRAY ARRAY['coach_athlete_owner', 'coach_athlete_worker'] LOOP
    IF has_schema_privilege(v_role, 'auth', 'USAGE')
       OR has_schema_privilege(v_role, 'extensions', 'USAGE')
       OR has_schema_privilege(v_role, 'vault', 'USAGE')
       OR has_schema_privilege(v_role, 'public', 'CREATE') THEN
      RAISE EXCEPTION '% must not reach auth, extensions or vault, or create in public', v_role;
    END IF;
  END LOOP;

  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated', 'service_role'] LOOP
    IF has_table_privilege(v_role, 'public.notification_outbox', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE')
       OR has_table_privilege(v_role, 'public.in_app_notifications', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE') THEN
      RAISE EXCEPTION '% must not have direct outbox or inbox table access', v_role;
    END IF;
  END LOOP;

  IF has_column_privilege('coach_athlete_worker', 'public.notification_outbox', 'secret_payload_ciphertext', 'SELECT') THEN
    RAISE EXCEPTION 'coach_athlete_worker must not read delivery ciphertext';
  END IF;

  FOR v_function IN
    SELECT p.oid, p.proname, pg_get_userbyid(p.proowner) AS owner_name, p.prosecdef
    FROM pg_proc AS p
    WHERE p.pronamespace = 'public'::regnamespace
      AND pg_get_userbyid(p.proowner) IN ('coach_athlete_owner', 'coach_athlete_worker')
  LOOP
    IF has_function_privilege('anon', v_function.oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'anon must not execute %', v_function.proname;
    END IF;
    IF has_function_privilege('service_role', v_function.oid, 'EXECUTE')
       <> (v_function.owner_name = 'coach_athlete_worker' AND v_function.prosecdef) THEN
      RAISE EXCEPTION 'service_role EXECUTE boundary mismatch on %', v_function.proname;
    END IF;
    IF v_function.owner_name = 'coach_athlete_worker'
       AND has_function_privilege('authenticated', v_function.oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'authenticated must not execute worker function %', v_function.proname;
    END IF;
  END LOOP;
END
$ca09_boundary$;
