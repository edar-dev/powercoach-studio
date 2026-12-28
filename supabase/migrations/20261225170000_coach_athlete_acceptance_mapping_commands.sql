-- RTI-08/09: acceptance transaction and mapping lifecycle.
-- The invitation, Auth email, Customer row, AthleteProfile, mapping and block checks
-- share the documented lock order. All writes remain in one database transaction.

CREATE FUNCTION public.accept_coach_athlete_invitation(
  p_invitation_id uuid,
  p_raw_token text,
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
  v_locator record;
  v_invite record;
  v_auth_email text;
  v_confirmed_at timestamptz;
  v_customer_ok boolean;
  v_profile_id uuid;
  v_profile_created boolean := false;
  v_mapping record;
  v_relationship_id uuid;
  v_blocked boolean := false;
  v_active_relationship boolean := false;
  v_idem record;
  v_receipt record;
  v_request_hash bytea;
  v_result_code text;
BEGIN
  IF v_actor IS NULL OR p_invitation_id IS NULL OR p_raw_token IS NULL
     OR p_raw_token = '' OR p_idempotency_key IS NULL
     OR char_length(p_idempotency_key) NOT BETWEEN 1 AND 200 THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  -- Locator read only: it is not trusted until all coordination locks are held.
  SELECT i.coach_user_id, i.customer_id, i.recipient_email_normalized
    INTO v_locator
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_invitation_id;

  IF v_locator.coach_user_id IS NULL OR v_locator.recipient_email_normalized IS NULL THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('coach-athlete:recipient-email:' || v_locator.recipient_email_normalized, 0)
  );
  PERFORM pg_advisory_xact_lock(
    hashtextextended('coach-athlete:auth-user:' || v_actor::text, 0)
  );

  -- Customer row is locked before any invitation row. Missing/archived/malformed
  -- Customer state is a fail-closed result, not an invitation to create a profile.
  v_customer_ok := public.coach_athlete_lock_customer(
    v_locator.coach_user_id, v_locator.customer_id
  );

  PERFORM 1
  FROM public.coach_athlete_invitations AS i
  WHERE i.recipient_email_normalized = v_locator.recipient_email_normalized
    AND i.status = 'pending'
  ORDER BY i.id
  FOR UPDATE;

  SELECT i.* INTO v_invite
  FROM public.coach_athlete_invitations AS i
  WHERE i.id = p_invitation_id
  FOR UPDATE;

  SELECT a.email, a.email_confirmed_at
    INTO v_auth_email, v_confirmed_at
  FROM public.coach_athlete_auth_context() AS a;

  -- Identity and token checks do not depend on the invitation state.
  IF v_invite.id IS NULL
     OR v_confirmed_at IS NULL
     OR lower(btrim(v_auth_email)) <> v_invite.recipient_email_normalized
     OR pg_catalog.sha256(convert_to(p_raw_token, 'UTF8'))
          IS DISTINCT FROM v_invite.token_hash THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  v_request_hash := pg_catalog.sha256(
    convert_to(
      jsonb_build_object(
        'invitation_id', p_invitation_id,
        'token_hash', encode(pg_catalog.sha256(convert_to(p_raw_token, 'UTF8')), 'hex')
      )::text,
      'UTF8'
    )
  );

  -- A completed receipt is replayed before the Pending check, because the first
  -- execution may itself have made the invitation terminal.
  SELECT i.request_hash, i.result_code, i.resource_id, i.completed_at
    INTO v_receipt
  FROM public.operation_idempotency AS i
  WHERE i.actor_user_id = v_actor
    AND i.operation = 'accept_coach_athlete_invitation'
    AND i.idempotency_key = p_idempotency_key
  FOR UPDATE;

  IF FOUND THEN
    IF v_receipt.request_hash IS DISTINCT FROM v_request_hash THEN
      RETURN jsonb_build_object('code', 'idempotency_conflict');
    END IF;
    IF v_receipt.completed_at IS NULL OR v_receipt.result_code IS NULL THEN
      RAISE EXCEPTION 'incomplete_idempotency_receipt' USING ERRCODE = '55000';
    END IF;
    IF v_receipt.result_code = 'accepted' THEN
      -- Current authorized projection, re-read now; never the stored response.
      SELECT r.id, r.status INTO v_relationship_id, v_result_code
      FROM public.coach_athlete_relationships AS r
      WHERE r.id = v_receipt.resource_id
        AND r.athlete_profile_id IN (
          SELECT ap.id FROM public.athlete_profiles AS ap WHERE ap.user_id = v_actor
        );
      IF v_relationship_id IS NULL THEN
        RETURN jsonb_build_object('code', 'invitation_unavailable');
      END IF;
      RETURN jsonb_build_object(
        'code', 'accepted',
        'relationship_id', v_relationship_id,
        'status', v_result_code,
        'replayed', true
      );
    END IF;
    RETURN jsonb_build_object('code', v_receipt.result_code, 'replayed', true);
  END IF;

  IF v_invite.status <> 'pending' THEN
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'accept_coach_athlete_invitation', p_idempotency_key, v_request_hash
  );

  IF v_idem.conflict THEN
    RETURN jsonb_build_object('code', 'idempotency_conflict');
  ELSIF v_idem.replayed THEN
    IF v_idem.result_code = 'accepted' THEN
      SELECT r.id, r.status INTO v_relationship_id, v_result_code
      FROM public.coach_athlete_relationships AS r
      WHERE r.id = v_idem.resource_id
        AND r.athlete_profile_id IN (
          SELECT ap.id FROM public.athlete_profiles AS ap WHERE ap.user_id = v_actor
        );
      IF v_relationship_id IS NOT NULL THEN
        RETURN jsonb_build_object(
          'code', 'accepted',
          'relationship_id', v_relationship_id,
          'status', v_result_code,
          'replayed', true
        );
      END IF;
      RETURN jsonb_build_object('code', 'invitation_unavailable');
    END IF;
    RETURN jsonb_build_object(
      'code', v_idem.result_code,
      'replayed', true
    );
  END IF;

  IF v_invite.expires_at <= now() THEN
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

    INSERT INTO public.coach_athlete_audit_events (
      event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
    )
    VALUES (
      gen_random_uuid(), v_actor, 'invitation_expired', 'invitation',
      p_invitation_id, 'expired', '{}'::jsonb
    );

    PERFORM public.coach_athlete_complete_idempotency(
      v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
      'invitation_expired', p_invitation_id
    );
    RETURN jsonb_build_object('code', 'invitation_expired');
  END IF;

  IF v_customer_ok IS NOT TRUE THEN
    UPDATE public.coach_athlete_invitations
    SET status = 'invalidated',
        invalidated_at = now(),
        invalidated_reason = 'customer_unavailable'
    WHERE recipient_email_normalized = v_locator.recipient_email_normalized
      AND status = 'pending';

    UPDATE public.notification_outbox AS o
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN o.status IN ('pending', 'claimed') THEN 'cancelled' ELSE o.status END,
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE o.resource_type = 'invitation'
      AND o.resource_id IN (
        SELECT i.id FROM public.coach_athlete_invitations AS i
        WHERE i.recipient_email_normalized = v_locator.recipient_email_normalized
          AND i.invalidated_reason = 'customer_unavailable'
      )
      AND o.secret_payload_ciphertext IS NOT NULL;

    INSERT INTO public.coach_athlete_audit_events (
      event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
    )
    VALUES (
      gen_random_uuid(), v_actor, 'invitation_invalidated', 'invitation',
      p_invitation_id, 'customer_unavailable', '{}'::jsonb
    );

    PERFORM public.coach_athlete_complete_idempotency(
      v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
      'customer_unavailable', p_invitation_id
    );
    RETURN jsonb_build_object('code', 'customer_unavailable');
  END IF;

  IF v_actor = v_invite.coach_user_id THEN
    PERFORM public.coach_athlete_complete_idempotency(
      v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
      'self_invite_not_allowed', p_invitation_id
    );
    RETURN jsonb_build_object('code', 'self_invite_not_allowed');
  END IF;

  -- Resolve identity only by the authenticated Auth user ID.
  SELECT ap.id INTO v_profile_id
  FROM public.athlete_profiles AS ap
  WHERE ap.user_id = v_actor
  FOR UPDATE;

  -- Read the mapping locator, then lock it after the AthleteProfile lock.
  SELECT m.* INTO v_mapping
  FROM public.coach_customer_athlete_mappings AS m
  WHERE m.coach_user_id = v_invite.coach_user_id
    AND m.customer_id = v_invite.customer_id;

  IF v_mapping.id IS NOT NULL THEN
    SELECT m.* INTO v_mapping
    FROM public.coach_customer_athlete_mappings AS m
    WHERE m.id = v_mapping.id
    FOR UPDATE;

    IF v_profile_id IS NULL OR v_mapping.athlete_profile_id <> v_profile_id THEN
      PERFORM public.coach_athlete_complete_idempotency(
        v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
        'mapping_conflict', p_invitation_id
      );
      RETURN jsonb_build_object('code', 'mapping_conflict');
    END IF;
  ELSIF v_profile_id IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM public.coach_customer_athlete_mappings AS m
      WHERE m.coach_user_id = v_invite.coach_user_id
        AND m.athlete_profile_id = v_profile_id
        AND m.archived_at IS NULL
    ) THEN
      PERFORM public.coach_athlete_complete_idempotency(
        v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
        'active_mapping_exists', p_invitation_id
      );
      RETURN jsonb_build_object('code', 'active_mapping_exists');
    END IF;
  END IF;

  IF v_profile_id IS NULL THEN
    INSERT INTO public.athlete_profiles (user_id)
    VALUES (v_actor)
    ON CONFLICT (user_id) DO NOTHING
    RETURNING id INTO v_profile_id;

    IF v_profile_id IS NULL THEN
      SELECT ap.id INTO v_profile_id
      FROM public.athlete_profiles AS ap
      WHERE ap.user_id = v_actor
      FOR UPDATE;
    ELSE
      v_profile_created := true;
    END IF;
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended(
      'coach-athlete:block:' || v_profile_id::text || ':' || v_invite.coach_user_id::text, 0
    )
  );

  SELECT EXISTS (
    SELECT 1 FROM public.athlete_coach_blocks AS b
    WHERE b.athlete_profile_id = v_profile_id
      AND b.coach_user_id = v_invite.coach_user_id
      AND b.removed_at IS NULL
  ) INTO v_blocked;

  IF v_blocked THEN
    UPDATE public.coach_athlete_invitations
    SET status = 'invalidated',
        invalidated_at = now(),
        invalidated_reason = 'coach_blocked'
    WHERE recipient_email_normalized = v_locator.recipient_email_normalized
      AND status = 'pending';

    UPDATE public.notification_outbox AS o
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN o.status IN ('pending', 'claimed') THEN 'cancelled' ELSE o.status END,
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE o.resource_type = 'invitation'
      AND o.resource_id IN (
        SELECT i.id FROM public.coach_athlete_invitations AS i
        WHERE i.recipient_email_normalized = v_locator.recipient_email_normalized
          AND i.invalidated_reason = 'coach_blocked'
      )
      AND o.secret_payload_ciphertext IS NOT NULL;

    INSERT INTO public.coach_athlete_audit_events (
      event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
    )
    VALUES (
      gen_random_uuid(), v_actor, 'invitation_invalidated', 'invitation',
      p_invitation_id, 'coach_blocked', '{}'::jsonb
    );

    PERFORM public.coach_athlete_complete_idempotency(
      v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
      'invitation_unavailable', p_invitation_id
    );
    RETURN jsonb_build_object('code', 'invitation_unavailable');
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.coach_athlete_relationships AS r
    WHERE r.athlete_profile_id = v_profile_id AND r.status = 'active'
  ) INTO v_active_relationship;

  IF v_active_relationship THEN
    UPDATE public.coach_athlete_invitations
    SET status = 'invalidated',
        invalidated_at = now(),
        invalidated_reason = 'active_relationship_exists'
    WHERE recipient_email_normalized = v_locator.recipient_email_normalized
      AND status = 'pending';

    UPDATE public.notification_outbox AS o
    SET secret_payload_ciphertext = NULL,
        secret_key_version = NULL,
        status = CASE WHEN o.status IN ('pending', 'claimed') THEN 'cancelled' ELSE o.status END,
        claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
    WHERE o.resource_type = 'invitation'
      AND o.resource_id IN (
        SELECT i.id FROM public.coach_athlete_invitations AS i
        WHERE i.recipient_email_normalized = v_locator.recipient_email_normalized
          AND i.invalidated_reason = 'active_relationship_exists'
      )
      AND o.secret_payload_ciphertext IS NOT NULL;

    INSERT INTO public.coach_athlete_audit_events (
      event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
    )
    VALUES (
      gen_random_uuid(), v_actor, 'invitation_invalidated', 'invitation',
      p_invitation_id, 'active_relationship_exists', '{}'::jsonb
    );

    PERFORM public.coach_athlete_complete_idempotency(
      v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
      'active_relationship_exists', p_invitation_id
    );
    RETURN jsonb_build_object('code', 'active_relationship_exists');
  END IF;

  IF v_mapping.id IS NULL THEN
    INSERT INTO public.coach_customer_athlete_mappings (
      coach_user_id, customer_id, athlete_profile_id
    )
    VALUES (v_invite.coach_user_id, v_invite.customer_id, v_profile_id)
    RETURNING * INTO v_mapping;
  ELSIF v_mapping.archived_at IS NOT NULL THEN
    UPDATE public.coach_customer_athlete_mappings
    SET archived_at = NULL, archived_by = NULL
    WHERE id = v_mapping.id
    RETURNING * INTO v_mapping;
  END IF;

  INSERT INTO public.coach_athlete_relationships (
    coach_user_id, customer_id, athlete_profile_id, mapping_id, invitation_id,
    status, activated_at
  )
  VALUES (
    v_invite.coach_user_id, v_invite.customer_id, v_profile_id,
    v_mapping.id, p_invitation_id, 'active', now()
  )
  RETURNING id INTO v_relationship_id;

  UPDATE public.coach_athlete_invitations
  SET status = 'accepted', responded_at = now()
  WHERE id = p_invitation_id AND status = 'pending';

  UPDATE public.coach_athlete_invitations
  SET status = 'invalidated',
      invalidated_at = now(),
      invalidated_reason = 'active_relationship_exists'
  WHERE recipient_email_normalized = v_locator.recipient_email_normalized
    AND status = 'pending'
    AND id <> p_invitation_id;

  UPDATE public.notification_outbox AS o
  SET secret_payload_ciphertext = NULL,
      secret_key_version = NULL,
      status = CASE WHEN o.status IN ('pending', 'claimed') THEN 'cancelled' ELSE o.status END,
      claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL
  WHERE o.resource_type = 'invitation'
    AND o.resource_id IN (
      SELECT i.id FROM public.coach_athlete_invitations AS i
      WHERE i.recipient_email_normalized = v_locator.recipient_email_normalized
        AND i.status <> 'pending'
    )
    AND o.secret_payload_ciphertext IS NOT NULL;

  -- D-06 / R-71: Coach in-app intent for the new relationship. The payload stays
  -- {relationship_id} with no secret or personal data. Delivery is deferred to CA-09.
  INSERT INTO public.notification_outbox (
    event_id, channel, resource_type, resource_id, template_key, payload
  )
  VALUES (
    gen_random_uuid(), 'in_app', 'relationship', v_relationship_id,
    'coach_athlete_invitation_accepted',
    jsonb_build_object('relationship_id', v_relationship_id)
  );

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'invitation_accepted', 'relationship',
    v_relationship_id, 'accepted',
    jsonb_build_object('mapping_reused', v_mapping.created_at < now())
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'accept_coach_athlete_invitation', p_idempotency_key,
    'accepted', v_relationship_id
  );

  RETURN jsonb_build_object(
    'code', 'accepted',
    'relationship_id', v_relationship_id,
    'status', 'active'
  );
END
$function$;

CREATE FUNCTION public.archive_coach_customer_athlete_mapping(
  p_mapping_id uuid,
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
  v_locator record;
  v_mapping record;
  v_idem record;
  v_request_hash bytea;
  v_result_code text;
BEGIN
  SELECT m.coach_user_id, m.athlete_profile_id
    INTO v_locator
  FROM public.coach_customer_athlete_mappings AS m
  WHERE m.id = p_mapping_id;

  IF v_actor IS NULL OR v_locator.coach_user_id IS DISTINCT FROM v_actor THEN
    RETURN jsonb_build_object('code', 'mapping_unavailable');
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('coach-athlete:auth-user:' || v_actor::text, 0));

  PERFORM 1 FROM public.athlete_profiles AS ap
  WHERE ap.id = v_locator.athlete_profile_id
  FOR UPDATE;

  SELECT m.* INTO v_mapping
  FROM public.coach_customer_athlete_mappings AS m
  WHERE m.id = p_mapping_id
  FOR UPDATE;

  v_request_hash := pg_catalog.sha256(
    convert_to(jsonb_build_object('mapping_id', p_mapping_id)::text, 'UTF8')
  );
  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'archive_coach_customer_athlete_mapping', p_idempotency_key, v_request_hash
  );

  IF v_idem.conflict THEN
    RETURN jsonb_build_object('code', 'idempotency_conflict');
  ELSIF v_idem.replayed THEN
    RETURN jsonb_build_object('code', v_idem.result_code, 'mapping_id', v_idem.resource_id, 'replayed', true);
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.coach_athlete_relationships AS r
    WHERE r.mapping_id = p_mapping_id AND r.status = 'active'
  ) THEN
    v_result_code := 'relationship_must_be_revoked_first';
  ELSIF v_mapping.archived_at IS NOT NULL THEN
    v_result_code := 'already_archived';
  ELSE
    UPDATE public.coach_customer_athlete_mappings
    SET archived_at = now(), archived_by = v_actor
    WHERE id = p_mapping_id;
    v_result_code := 'archived';
  END IF;

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'mapping_archive', 'mapping',
    p_mapping_id, v_result_code, '{}'::jsonb
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'archive_coach_customer_athlete_mapping', p_idempotency_key,
    v_result_code, p_mapping_id
  );

  RETURN jsonb_build_object('code', v_result_code, 'mapping_id', p_mapping_id);
END
$function$;

CREATE FUNCTION public.reactivate_coach_customer_athlete_mapping(
  p_mapping_id uuid,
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
  v_locator record;
  v_customer_ok boolean;
  v_mapping record;
  v_idem record;
  v_request_hash bytea;
  v_result_code text;
BEGIN
  SELECT m.coach_user_id, m.customer_id, m.athlete_profile_id
    INTO v_locator
  FROM public.coach_customer_athlete_mappings AS m
  WHERE m.id = p_mapping_id;

  IF v_actor IS NULL OR v_locator.coach_user_id IS DISTINCT FROM v_actor THEN
    RETURN jsonb_build_object('code', 'mapping_unavailable');
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('coach-athlete:auth-user:' || v_actor::text, 0));

  v_customer_ok := public.coach_athlete_lock_customer(
    v_actor, v_locator.customer_id
  );

  PERFORM 1 FROM public.athlete_profiles AS ap
  WHERE ap.id = v_locator.athlete_profile_id
  FOR UPDATE;

  SELECT m.* INTO v_mapping
  FROM public.coach_customer_athlete_mappings AS m
  WHERE m.id = p_mapping_id
  FOR UPDATE;

  v_request_hash := pg_catalog.sha256(
    convert_to(jsonb_build_object('mapping_id', p_mapping_id)::text, 'UTF8')
  );
  SELECT * INTO v_idem
  FROM public.coach_athlete_claim_idempotency(
    v_actor, 'reactivate_coach_customer_athlete_mapping', p_idempotency_key, v_request_hash
  );

  IF v_idem.conflict THEN
    RETURN jsonb_build_object('code', 'idempotency_conflict');
  ELSIF v_idem.replayed THEN
    RETURN jsonb_build_object('code', v_idem.result_code, 'mapping_id', v_idem.resource_id, 'replayed', true);
  END IF;

  IF v_customer_ok IS NOT TRUE THEN
    v_result_code := 'customer_unavailable';
  ELSIF v_mapping.archived_at IS NULL THEN
    v_result_code := 'already_active';
  ELSIF EXISTS (
    SELECT 1 FROM public.coach_customer_athlete_mappings AS m
    WHERE m.coach_user_id = v_actor
      AND m.athlete_profile_id = v_locator.athlete_profile_id
      AND m.archived_at IS NULL
      AND m.id <> p_mapping_id
  ) THEN
    v_result_code := 'active_mapping_exists';
  ELSE
    UPDATE public.coach_customer_athlete_mappings
    SET archived_at = NULL, archived_by = NULL
    WHERE id = p_mapping_id;
    v_result_code := 'reactivated';
  END IF;

  INSERT INTO public.coach_athlete_audit_events (
    event_id, actor_user_id, event_type, resource_type, resource_id, outcome, metadata
  )
  VALUES (
    gen_random_uuid(), v_actor, 'mapping_reactivation', 'mapping',
    p_mapping_id, v_result_code, '{}'::jsonb
  );

  PERFORM public.coach_athlete_complete_idempotency(
    v_actor, 'reactivate_coach_customer_athlete_mapping', p_idempotency_key,
    v_result_code, p_mapping_id
  );

  RETURN jsonb_build_object('code', v_result_code, 'mapping_id', p_mapping_id);
END
$function$;

GRANT CREATE ON SCHEMA public TO coach_athlete_owner;
-- Grant the migration executor temporary SET ROLE authority for ownership
-- transfer and ACL normalization; revoke it again at the end of this migration.
GRANT coach_athlete_owner TO CURRENT_USER WITH SET TRUE;

ALTER FUNCTION public.accept_coach_athlete_invitation(uuid, text, text)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.archive_coach_customer_athlete_mapping(uuid, text)
  OWNER TO coach_athlete_owner;
ALTER FUNCTION public.reactivate_coach_customer_athlete_mapping(uuid, text)
  OWNER TO coach_athlete_owner;

-- Normalize the complete public RPC ACL while acting as its dedicated owner.
SET ROLE coach_athlete_owner;

REVOKE ALL ON FUNCTION public.coach_athlete_claim_idempotency(uuid, text, text, bytea)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.coach_athlete_complete_idempotency(uuid, text, text, text, uuid)
  FROM PUBLIC, anon, authenticated, service_role;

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
REVOKE ALL ON FUNCTION public.accept_coach_athlete_invitation(uuid, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.accept_coach_athlete_invitation(uuid, text, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.archive_coach_customer_athlete_mapping(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.archive_coach_customer_athlete_mapping(uuid, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.reactivate_coach_customer_athlete_mapping(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reactivate_coach_customer_athlete_mapping(uuid, text)
  TO authenticated;

RESET ROLE;

-- Helpers owned by postgres and trigger functions are never directly callable by
-- clients or service_role. Only the dedicated function owner can call the helpers.
REVOKE ALL ON FUNCTION public.coach_athlete_auth_context()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_auth_context()
  TO coach_athlete_owner;
REVOKE ALL ON FUNCTION public.coach_athlete_lock_customer(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_lock_customer(uuid, text)
  TO coach_athlete_owner;
REVOKE ALL ON FUNCTION public.coach_athlete_encrypt_delivery_secret(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_encrypt_delivery_secret(text)
  TO coach_athlete_owner;
REVOKE ALL ON FUNCTION public.coach_athlete_generate_delivery_token()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_generate_delivery_token()
  TO coach_athlete_owner;

REVOKE ALL ON FUNCTION public.prevent_coach_athlete_mapping_identity_change()
  FROM PUBLIC, anon, authenticated, service_role, coach_athlete_owner;
REVOKE ALL ON FUNCTION public.guard_coach_athlete_invitation_update()
  FROM PUBLIC, anon, authenticated, service_role, coach_athlete_owner;

-- Only the temporary SET ROLE grant above is revoked here. The PostgreSQL 16+
-- implicit ADMIN-only membership created by CREATE ROLE is owned by the bootstrap
-- superuser and cannot be revoked by the executor; FND-03 asserts it separately.
REVOKE coach_athlete_owner FROM CURRENT_USER;
REVOKE CREATE ON SCHEMA public FROM coach_athlete_owner;

DO $coach_athlete_protected_schema_boundary$
DECLARE
  v_function regprocedure;
BEGIN
  IF has_schema_privilege('coach_athlete_owner', 'auth', 'USAGE')
     OR has_schema_privilege('coach_athlete_owner', 'extensions', 'USAGE')
     OR has_schema_privilege('coach_athlete_owner', 'vault', 'USAGE')
     OR has_schema_privilege('coach_athlete_owner', 'public', 'CREATE') THEN
    RAISE EXCEPTION 'coach_athlete_owner must not have USAGE on auth/extensions/vault or CREATE on public';
  END IF;

  FOREACH v_function IN ARRAY ARRAY[
    'public.coach_athlete_auth_context()'::regprocedure,
    'public.coach_athlete_lock_customer(uuid,text)'::regprocedure,
    'public.coach_athlete_encrypt_delivery_secret(text)'::regprocedure,
    'public.coach_athlete_generate_delivery_token()'::regprocedure
  ] LOOP
    IF has_function_privilege('anon', v_function, 'EXECUTE')
       OR has_function_privilege('authenticated', v_function, 'EXECUTE')
       OR has_function_privilege('service_role', v_function, 'EXECUTE')
       OR NOT has_function_privilege('coach_athlete_owner', v_function, 'EXECUTE')
       OR pg_get_userbyid((SELECT proowner FROM pg_proc WHERE oid = v_function)) <> 'postgres' THEN
      RAISE EXCEPTION 'Coach-Athlete protected-schema helper ACL/owner mismatch: %', v_function;
    END IF;
  END LOOP;
END
$coach_athlete_protected_schema_boundary$;
