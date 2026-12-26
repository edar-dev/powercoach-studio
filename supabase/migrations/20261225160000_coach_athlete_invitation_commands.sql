-- RTI-07: invitation and block commands.
-- Every mutation derives actor identity from the postgres-owned Auth context helper
-- (auth.uid() resolved against auth.users), uses transaction-scoped
-- coordination locks, writes an idempotency receipt and keeps delivery secrets encrypted.

CREATE FUNCTION public.create_coach_athlete_invitation(
  p_customer_id text,
  p_recipient_email text,
  p_message text,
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
  v_request_hash bytea;
  v_idem record;
  v_pending record;
  v_profile_id uuid;
  v_mapping_id uuid;
  v_blocked boolean := false;
  v_active boolean := false;
  v_result_code text := 'created';
  v_invitation_id uuid;
  v_created_at timestamptz;
  v_expires_at timestamptz;
  v_token text;
  v_token_hash bytea;
  v_ciphertext bytea;
  v_event_id uuid;
BEGIN
  IF v_actor IS NULL THEN
    RETURN jsonb_build_object('code', 'unauthenticated');
  END IF;

  IF p_customer_id IS NULL OR btrim(p_customer_id) = ''
     OR p_recipient_email IS NULL OR btrim(p_recipient_email) = ''
     OR char_length(p_recipient_email) > 320
     OR position('@' IN btrim(p_recipient_email)) < 2
     OR p_message IS NOT NULL AND char_length(p_message) > 4000
     OR p_idempotency_key IS NULL OR char_length(p_idempotency_key) NOT BETWEEN 1 AND 200 THEN
    RETURN jsonb_build_object('code', 'invalid_input');
  END IF;

  v_email := lower(btrim(p_recipient_email));
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('coach-athlete:recipient-email:' || v_email, 0)
  );
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('coach-athlete:auth-user:' || v_actor::text, 0)
  );

  IF public.coach_athlete_lock_customer(v_actor, p_customer_id) IS NOT TRUE THEN
    v_result_code := 'customer_unavailable';
  END IF;

  -- Lock the existing Coach/Customer Pending invitation before mapping/profile
  -- rows, preserving the documented Customer -> Pending -> Profile -> Mapping order.
  SELECT i.id, i.recipient_email_normalized, i.expires_at
    INTO v_pending
  FROM public.coach_athlete_invitations AS i
  WHERE i.coach_user_id = v_actor
    AND i.customer_id = p_customer_id
    AND i.status = 'pending'
  ORDER BY i.id
  LIMIT 1
  FOR UPDATE;

  IF v_pending.id IS NOT NULL AND v_pending.expires_at <= now() THEN
    UPDATE public.coach_athlete_invitations
    SET status = 'expired', expired_at = now()
    WHERE id = v_pending.id;

    UPDATE public.notification_outbox
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN status IN ('pending', 'claimed') THEN 'cancelled' ELSE status END,
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE resource_type = 'invitation' AND resource_id = v_pending.id
      AND secret_payload_ciphertext IS NOT NULL;

    v_pending.id := NULL;
  ELSIF v_pending.id IS NOT NULL AND v_result_code = 'created' THEN
    IF v_pending.recipient_email_normalized = v_email THEN
      v_result_code := 'existing_pending';
    ELSE
      v_result_code := 'invitation_unavailable';
    END IF;
  END IF;

  IF v_result_code = 'created' THEN
    -- A mapped target can be checked without resolving anyone by recipient email.
    SELECT m.id, m.athlete_profile_id
      INTO v_mapping_id, v_profile_id
    FROM public.coach_customer_athlete_mappings AS m
    WHERE m.coach_user_id = v_actor AND m.customer_id = p_customer_id;

    IF v_mapping_id IS NOT NULL THEN
      PERFORM 1 FROM public.athlete_profiles AS ap
      WHERE ap.id = v_profile_id
      FOR UPDATE;

      PERFORM 1 FROM public.coach_customer_athlete_mappings AS m
      WHERE m.id = v_mapping_id
      FOR UPDATE;

      PERFORM pg_catalog.pg_advisory_xact_lock(
        pg_catalog.hashtextextended(
          'coach-athlete:block:' || v_profile_id::text || ':' || v_actor::text, 0
        )
      );

      SELECT EXISTS (
        SELECT 1 FROM public.athlete_coach_blocks AS b
        WHERE b.athlete_profile_id = v_profile_id
          AND b.coach_user_id = v_actor
          AND b.removed_at IS NULL
      ) INTO v_blocked;

      SELECT EXISTS (
        SELECT 1 FROM public.coach_athlete_relationships AS r
        WHERE r.athlete_profile_id = v_profile_id
          AND r.status = 'active'
      ) INTO v_active;

      IF v_blocked OR v_active THEN
        v_result_code := 'invitation_unavailable';
      END IF;
    END IF;
  END IF;

  v_request_hash := pg_catalog.sha256(
    pg_catalog.convert_to(
      pg_catalog.jsonb_build_object(
        'customer_id', p_customer_id,
        'recipient_email', p_recipient_email,
        'message', p_message
      )::text,
      'UTF8'
    )
  );

  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'create_coach_athlete_invitation', p_idempotency_key, v_request_hash
  );

  IF v_idem.conflict THEN
    RETURN jsonb_build_object('code', 'idempotency_conflict');
  END IF;

  IF v_idem.replayed THEN
    RETURN jsonb_build_object(
      'code', v_idem.result_code,
      'invitation_id', v_idem.resource_id,
      'replayed', true
    );
  END IF;

  IF v_result_code <> 'created' THEN
    PERFORM public.coach_athlete_complete_idempotency(
      v_actor, 'create_coach_athlete_invitation', p_idempotency_key,
      v_result_code, CASE WHEN v_result_code = 'existing_pending' THEN v_pending.id ELSE NULL END
    );
    RETURN jsonb_build_object(
      'code', v_result_code,
      'invitation_id', CASE WHEN v_result_code = 'existing_pending' THEN v_pending.id ELSE NULL END
    );
  END IF;

  v_token := public.coach_athlete_generate_delivery_token();
  v_token_hash := pg_catalog.sha256(pg_catalog.convert_to(v_token, 'UTF8'));

  BEGIN
    v_ciphertext := public.coach_athlete_encrypt_delivery_secret(v_token);
  EXCEPTION WHEN SQLSTATE '55000' THEN
    PERFORM public.coach_athlete_complete_idempotency(
      v_actor, 'create_coach_athlete_invitation', p_idempotency_key,
      'dependency_unavailable', NULL
    );
    RETURN jsonb_build_object('code', 'dependency_unavailable');
  END;

  v_created_at := pg_catalog.clock_timestamp();
  v_expires_at := v_created_at + interval '7 days';

  INSERT INTO public.coach_athlete_invitations (
    coach_user_id, customer_id, recipient_email, token_hash, status,
    message, created_at, expires_at
  )
  VALUES (
    v_actor, p_customer_id, p_recipient_email, v_token_hash, 'pending',
    p_message, v_created_at, v_expires_at
  )
  RETURNING id INTO v_invitation_id;

  v_event_id := gen_random_uuid();
  INSERT INTO public.notification_outbox (
    event_id, channel, resource_type, resource_id, template_key, payload,
    secret_payload_ciphertext, secret_key_version
  )
  VALUES (
    v_event_id, 'email', 'invitation', v_invitation_id,
    'coach_athlete_invitation',
    jsonb_build_object('invitation_id', v_invitation_id),
    v_ciphertext, 'v1'
  );

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'invitation_created', 'invitation',
    v_invitation_id, 'created', jsonb_build_object('customer_context_present', true)
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'create_coach_athlete_invitation', p_idempotency_key,
    'created', v_invitation_id
  );

  RETURN jsonb_build_object(
    'code', 'created',
    'invitation_id', v_invitation_id,
    'status', 'pending',
    'expires_at', v_expires_at,
    'delivery_state', 'queued'
  );
END
$function$;

CREATE FUNCTION public.list_my_coach_invitations(
  p_cursor_created_at timestamptz DEFAULT NULL,
  p_cursor_id uuid DEFAULT NULL,
  p_status text DEFAULT NULL,
  p_page_size integer DEFAULT 50
)
RETURNS TABLE (
  invitation_id uuid,
  customer_id text,
  recipient_email text,
  status text,
  created_at timestamptz,
  expires_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT i.id, i.customer_id, i.recipient_email, i.status, i.created_at, i.expires_at
  FROM public.coach_athlete_invitations AS i
  WHERE i.coach_user_id = (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a)
    AND (p_status IS NULL OR i.status = p_status)
    AND (
      (p_cursor_created_at IS NULL AND p_cursor_id IS NULL)
      OR
      (p_cursor_created_at IS NOT NULL AND p_cursor_id IS NOT NULL
       AND (i.created_at, i.id) < (p_cursor_created_at, p_cursor_id))
    )
  ORDER BY i.created_at DESC, i.id DESC
  LIMIT least(greatest(coalesce(p_page_size, 50), 1), 100)
$function$;

CREATE FUNCTION public.list_my_invitation_inbox(
  p_cursor_created_at timestamptz DEFAULT NULL,
  p_cursor_id uuid DEFAULT NULL,
  p_page_size integer DEFAULT 50
)
RETURNS TABLE (
  invitation_id uuid,
  message text,
  created_at timestamptz,
  expires_at timestamptz,
  inviter_label text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_email text;
  v_confirmed_at timestamptz;
BEGIN
  SELECT a.email, a.email_confirmed_at
    INTO v_email, v_confirmed_at
  FROM public.coach_athlete_auth_context() AS a;

  IF v_email IS NULL OR v_confirmed_at IS NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT i.id, i.message, i.created_at, i.expires_at, 'Coach'::text
  FROM public.coach_athlete_invitations AS i
  WHERE i.recipient_email_normalized = lower(btrim(v_email))
    AND i.status = 'pending'
    AND i.expires_at > now()
    AND (
      (p_cursor_created_at IS NULL AND p_cursor_id IS NULL)
      OR
      (p_cursor_created_at IS NOT NULL AND p_cursor_id IS NOT NULL
       AND (i.created_at, i.id) < (p_cursor_created_at, p_cursor_id))
    )
  ORDER BY i.created_at DESC, i.id DESC
  LIMIT least(greatest(coalesce(p_page_size, 50), 1), 100);
END
$function$;

CREATE FUNCTION public.resend_coach_athlete_invitation(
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
  v_invite record;
  v_ciphertext bytea;
  v_key_version text;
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

  PERFORM pg_advisory_xact_lock(
    hashtextextended('coach-athlete:recipient-email:' || v_email, 0)
  );
  PERFORM pg_advisory_xact_lock(
    hashtextextended('coach-athlete:auth-user:' || v_actor::text, 0)
  );

  SELECT i.* INTO v_invite
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_invitation_id
  FOR UPDATE;

  IF v_invite.id IS NULL OR v_invite.coach_user_id <> v_actor THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  v_request_hash := pg_catalog.sha256(
    convert_to(jsonb_build_object('invitation_id', p_invitation_id)::text, 'UTF8')
  );
  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'resend_coach_athlete_invitation', p_idempotency_key, v_request_hash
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
    SELECT o.secret_payload_ciphertext, o.secret_key_version
      INTO v_ciphertext, v_key_version
    FROM public.notification_outbox AS o
    WHERE o.resource_type = 'invitation'
      AND o.resource_id = p_invitation_id
      AND o.secret_payload_ciphertext IS NOT NULL
    ORDER BY o.created_at DESC, o.id DESC
    LIMIT 1
    FOR UPDATE;

    IF v_ciphertext IS NULL OR v_key_version IS NULL THEN
      v_result_code := 'dependency_unavailable';
    ELSE
      INSERT INTO public.notification_outbox (
        event_id, channel, resource_type, resource_id, template_key, payload,
        secret_payload_ciphertext, secret_key_version
      )
      VALUES (
        gen_random_uuid(), 'email', 'invitation', p_invitation_id,
        'coach_athlete_invitation',
        jsonb_build_object('invitation_id', p_invitation_id),
        v_ciphertext, v_key_version
      );
      v_result_code := 'delivery_queued';
    END IF;
  END IF;

  IF v_result_code IN ('invitation_expired', 'invitation_unavailable') THEN
    UPDATE public.notification_outbox
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN status IN ('pending', 'claimed') THEN 'cancelled' ELSE status END,
        claimed_by = NULL,
        lease_token = NULL,
        lease_expires_at = NULL
    WHERE resource_type = 'invitation' AND resource_id = p_invitation_id
      AND secret_payload_ciphertext IS NOT NULL;
  END IF;

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'invitation_resend', 'invitation',
    p_invitation_id, v_result_code, '{}'::jsonb
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'resend_coach_athlete_invitation', p_idempotency_key,
    v_result_code, p_invitation_id
  );

  RETURN jsonb_build_object('code', v_result_code, 'invitation_id', p_invitation_id);
END
$function$;

CREATE FUNCTION public.revoke_coach_athlete_invitation(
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

  IF v_invite.id IS NULL OR v_invite.coach_user_id <> v_actor THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  v_request_hash := pg_catalog.sha256(
    convert_to(jsonb_build_object('invitation_id', p_invitation_id)::text, 'UTF8')
  );
  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'revoke_coach_athlete_invitation', p_idempotency_key, v_request_hash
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
    SET status = 'revoked', revoked_at = now()
    WHERE id = p_invitation_id;
    v_result_code := 'revoked';
  END IF;

  IF v_result_code IN ('revoked', 'invitation_expired') THEN
    UPDATE public.notification_outbox
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN status IN ('pending', 'claimed') THEN 'cancelled' ELSE status END,
        claimed_by = NULL,
        lease_token = NULL,
        lease_expires_at = NULL
    WHERE resource_type = 'invitation' AND resource_id = p_invitation_id
      AND secret_payload_ciphertext IS NOT NULL;
  END IF;

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'invitation_revocation', 'invitation',
    p_invitation_id, v_result_code, '{}'::jsonb
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'revoke_coach_athlete_invitation', p_idempotency_key,
    v_result_code, p_invitation_id
  );

  RETURN jsonb_build_object('code', v_result_code, 'invitation_id', p_invitation_id);
END
$function$;

CREATE FUNCTION public.reject_coach_athlete_invitation(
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
    v_result_code := 'rejected';

    INSERT INTO public.notification_outbox (
      event_id, channel, resource_type, resource_id, template_key, payload
    )
    VALUES (
      gen_random_uuid(), 'email', 'invitation', p_invitation_id,
      'coach_athlete_invitation_rejected',
      jsonb_build_object('invitation_id', p_invitation_id)
    );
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

CREATE FUNCTION public.block_coach(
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
  v_invite record;
  v_auth_email text;
  v_confirmed_at timestamptz;
  v_profile_id uuid;
  v_idem record;
  v_receipt record;
  v_request_hash bytea;
BEGIN
  SELECT i.coach_user_id, i.recipient_email_normalized
    INTO v_invite
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_invitation_id;

  IF v_actor IS NULL OR v_invite.coach_user_id IS NULL THEN
    RETURN jsonb_build_object('code', 'block_unavailable');
  END IF;
  v_email := v_invite.recipient_email_normalized;

  PERFORM pg_advisory_xact_lock(hashtextextended('coach-athlete:recipient-email:' || v_email, 0));
  PERFORM pg_advisory_xact_lock(hashtextextended('coach-athlete:auth-user:' || v_actor::text, 0));

  PERFORM 1
  FROM public.coach_athlete_invitations AS i
  WHERE i.recipient_email_normalized = v_email AND i.status = 'pending'
  ORDER BY i.id
  FOR UPDATE;

  SELECT a.email, a.email_confirmed_at
    INTO v_auth_email, v_confirmed_at
  FROM public.coach_athlete_auth_context() AS a;

  IF v_confirmed_at IS NULL OR lower(btrim(v_auth_email)) <> v_email THEN
    RETURN jsonb_build_object('code', 'block_unavailable');
  END IF;

  SELECT ap.id INTO v_profile_id
  FROM public.athlete_profiles AS ap
  WHERE ap.user_id = v_actor
  FOR UPDATE;

  IF v_profile_id IS NULL THEN
    RETURN jsonb_build_object('code', 'block_unavailable');
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('coach-athlete:block:' || v_profile_id::text || ':' || v_invite.coach_user_id::text, 0)
  );

  SELECT i.coach_user_id, i.recipient_email_normalized, i.status, i.expires_at
    INTO v_invite
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_invitation_id
  FOR UPDATE;

  v_request_hash := pg_catalog.sha256(
    convert_to(jsonb_build_object('invitation_id', p_invitation_id)::text, 'UTF8')
  );

  -- A completed receipt is replayed before the Pending check, because the first
  -- execution itself invalidated this invitation.
  SELECT i.request_hash, i.result_code, i.completed_at
    INTO v_receipt
  FROM public.operation_idempotency AS i
  WHERE i.actor_user_id = v_actor
    AND i.operation = 'block_coach'
    AND i.idempotency_key = p_idempotency_key
  FOR UPDATE;

  IF FOUND THEN
    IF v_receipt.request_hash IS DISTINCT FROM v_request_hash THEN
      RETURN jsonb_build_object('code', 'idempotency_conflict');
    END IF;
    IF v_receipt.completed_at IS NULL OR v_receipt.result_code IS NULL THEN
      RAISE EXCEPTION 'incomplete_idempotency_receipt' USING ERRCODE = '55000';
    END IF;
    RETURN jsonb_build_object('code', v_receipt.result_code, 'replayed', true);
  END IF;

  IF v_invite.status = 'pending' AND v_invite.expires_at <= now() THEN
    UPDATE public.coach_athlete_invitations
    SET status = 'expired', expired_at = now()
    WHERE id = p_invitation_id;

    UPDATE public.notification_outbox
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN status IN ('pending', 'claimed') THEN 'cancelled' ELSE status END,
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE resource_type = 'invitation' AND resource_id = p_invitation_id
      AND secret_payload_ciphertext IS NOT NULL;

    RETURN jsonb_build_object('code', 'block_unavailable');
  END IF;

  IF v_invite.status <> 'pending'
     OR v_invite.recipient_email_normalized <> v_email
     OR v_invite.coach_user_id IS NULL THEN
    RETURN jsonb_build_object('code', 'block_unavailable');
  END IF;

  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'block_coach', p_idempotency_key, v_request_hash
  );

  IF v_idem.conflict THEN
    RETURN jsonb_build_object('code', 'idempotency_conflict');
  ELSIF v_idem.replayed THEN
    RETURN jsonb_build_object('code', v_idem.result_code, 'replayed', true);
  END IF;

  INSERT INTO public.athlete_coach_blocks (athlete_profile_id, coach_user_id)
  VALUES (v_profile_id, v_invite.coach_user_id)
  ON CONFLICT DO NOTHING;

  UPDATE public.coach_athlete_invitations
  SET status = 'invalidated',
      invalidated_at = now(),
      invalidated_reason = 'coach_blocked'
  WHERE coach_user_id = v_invite.coach_user_id
    AND recipient_email_normalized = v_email
    AND status = 'pending';

  UPDATE public.notification_outbox AS o
  SET secret_payload_ciphertext = NULL,
      secret_key_version = NULL,
      status = CASE WHEN o.status IN ('pending', 'claimed') THEN 'cancelled' ELSE o.status END,
      claimed_by = NULL,
      lease_token = NULL,
      lease_expires_at = NULL
  WHERE o.resource_type = 'invitation'
    AND o.resource_id IN (
      SELECT i.id FROM public.coach_athlete_invitations AS i
      WHERE i.coach_user_id = v_invite.coach_user_id
        AND i.recipient_email_normalized = v_email
        AND i.invalidated_reason = 'coach_blocked'
    )
    AND o.secret_payload_ciphertext IS NOT NULL;

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'coach_blocked', 'invitation',
    p_invitation_id, 'blocked', '{}'::jsonb
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'block_coach', p_idempotency_key, 'blocked', p_invitation_id
  );

  RETURN jsonb_build_object('code', 'blocked');
END
$function$;

-- Transfer all user-facing RPCs to the dedicated non-login, NOBYPASSRLS owner.
GRANT CREATE ON SCHEMA public TO coach_athlete_owner;
GRANT coach_athlete_owner TO CURRENT_USER;

ALTER FUNCTION public.create_coach_athlete_invitation(text, text, text, text)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.list_my_coach_invitations(timestamptz, uuid, text, integer)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.list_my_invitation_inbox(timestamptz, uuid, integer)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.resend_coach_athlete_invitation(uuid, text)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.revoke_coach_athlete_invitation(uuid, text)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.reject_coach_athlete_invitation(uuid, text)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.block_coach(uuid, text)
  OWNER TO coach_athlete_owner;

-- Apply ACLs while acting as the dedicated function owner. In PostgreSQL 16+
-- the migration executor must use the temporary SET ROLE membership before it
-- is revoked; otherwise these owner-only ACL statements can become no-ops.
SET ROLE coach_athlete_owner;

REVOKE ALL ON FUNCTION public.create_coach_athlete_invitation(text, text, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_coach_athlete_invitation(text, text, text, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.list_my_coach_invitations(timestamptz, uuid, text, integer)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_my_coach_invitations(timestamptz, uuid, text, integer)
  TO authenticated;
REVOKE ALL ON FUNCTION public.list_my_invitation_inbox(timestamptz, uuid, integer)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_my_invitation_inbox(timestamptz, uuid, integer)
  TO authenticated;
REVOKE ALL ON FUNCTION public.resend_coach_athlete_invitation(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.resend_coach_athlete_invitation(uuid, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.revoke_coach_athlete_invitation(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.revoke_coach_athlete_invitation(uuid, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.reject_coach_athlete_invitation(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reject_coach_athlete_invitation(uuid, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.block_coach(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.block_coach(uuid, text)
  TO authenticated;

RESET ROLE;
REVOKE coach_athlete_owner FROM CURRENT_USER;
REVOKE CREATE ON SCHEMA public FROM coach_athlete_owner;

DO $coach_athlete_rpc_acl$
DECLARE
  v_function regprocedure;
BEGIN
  FOREACH v_function IN ARRAY ARRAY[
    'public.create_coach_athlete_invitation(text,text,text,text)'::regprocedure,
    'public.list_my_coach_invitations(timestamptz,uuid,text,integer)'::regprocedure,
    'public.list_my_invitation_inbox(timestamptz,uuid,integer)'::regprocedure,
    'public.resend_coach_athlete_invitation(uuid,text)'::regprocedure,
    'public.revoke_coach_athlete_invitation(uuid,text)'::regprocedure,
    'public.reject_coach_athlete_invitation(uuid,text)'::regprocedure,
    'public.block_coach(uuid,text)'::regprocedure
  ] LOOP
    IF NOT has_function_privilege('authenticated', v_function, 'EXECUTE') THEN
      RAISE EXCEPTION 'Authenticated role cannot execute Coach-Athlete RPC: %', v_function;
    END IF;
    IF has_function_privilege('anon', v_function, 'EXECUTE')
       OR has_function_privilege('service_role', v_function, 'EXECUTE') THEN
      RAISE EXCEPTION 'Coach-Athlete RPC unexpectedly executable by anon/service_role: %', v_function;
    END IF;
  END LOOP;
END
$coach_athlete_rpc_acl$;
