-- RTI-06: narrow server-only helpers and the common idempotency envelope.
-- Customer/Auth access helpers are separately owned by postgres so the application
-- function owner never receives direct access to auth.users or coach_entities.
--
-- coach_athlete_owner deliberately has no USAGE on the auth or extensions schemas.
-- On the pinned Supabase runtime the auth schema is owned by supabase_admin and the
-- migration executor (postgres) holds USAGE without grant option, so a GRANT to the
-- function owner would be a warning-only no-op. Every protected-schema access the
-- RPCs need therefore goes through the postgres-owned helpers below, executable
-- only by coach_athlete_owner. SHA-256 uses core pg_catalog.sha256(), which needs
-- no schema privilege.

-- The only path to the caller's identity: the Auth subject of the current request,
-- resolved against auth.users. No row means no authenticated actor.
CREATE FUNCTION public.coach_athlete_auth_context()
RETURNS TABLE (user_id uuid, email text, email_confirmed_at timestamptz)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT u.id, u.email, u.email_confirmed_at
  FROM auth.users AS u
  WHERE u.id = auth.uid()
$function$;

ALTER FUNCTION public.coach_athlete_auth_context() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.coach_athlete_auth_context()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_auth_context()
  TO coach_athlete_owner;

CREATE FUNCTION public.coach_athlete_lock_customer(
  p_coach_user_id uuid,
  p_customer_id text
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_deleted boolean;
  v_archived jsonb;
BEGIN
  IF p_coach_user_id IS NULL OR p_customer_id IS NULL OR btrim(p_customer_id) = '' THEN
    RETURN false;
  END IF;

  SELECT ce.deleted, ce.payload -> 'isArchived'
    INTO v_deleted, v_archived
  FROM public.coach_entities AS ce
  WHERE ce.user_id = p_coach_user_id
    AND ce.type = 'customer'
    AND ce.id = p_customer_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  -- Missing, malformed or non-boolean archive state fails closed. The Flutter
  -- Customer serializer persists isArchived as a JSON boolean.
  RETURN COALESCE(
    v_deleted IS FALSE
    AND jsonb_typeof(v_archived) = 'boolean'
    AND v_archived = 'false'::jsonb,
    false
  );
END
$function$;

ALTER FUNCTION public.coach_athlete_lock_customer(uuid, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.coach_athlete_lock_customer(uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_lock_customer(uuid, text)
  TO coach_athlete_owner;

CREATE FUNCTION public.coach_athlete_encrypt_delivery_secret(p_plaintext text)
RETURNS bytea
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_secret text;
BEGIN
  IF p_plaintext IS NULL OR p_plaintext = '' THEN
    RAISE EXCEPTION 'invalid_delivery_secret' USING ERRCODE = '22023';
  END IF;

  SELECT ds.decrypted_secret
    INTO v_secret
  FROM vault.decrypted_secrets AS ds
  WHERE ds.name = 'coach_athlete_outbox_v1';

  IF v_secret IS NULL OR v_secret = '' THEN
    RAISE EXCEPTION 'dependency_unavailable' USING ERRCODE = '55000';
  END IF;

  RETURN extensions.pgp_sym_encrypt(
    p_plaintext,
    v_secret,
    'cipher-algo=aes256, compress-algo=0'
  );
END
$function$;

ALTER FUNCTION public.coach_athlete_encrypt_delivery_secret(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.coach_athlete_encrypt_delivery_secret(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_encrypt_delivery_secret(text)
  TO coach_athlete_owner;

-- Fixed-size invitation delivery token: 32 random bytes from pgcrypto, hex encoded.
-- No parameters, so a caller cannot widen it into a general random-bytes primitive.
CREATE FUNCTION public.coach_athlete_generate_delivery_token()
RETURNS text
LANGUAGE sql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT pg_catalog.encode(extensions.gen_random_bytes(32), 'hex')
$function$;

ALTER FUNCTION public.coach_athlete_generate_delivery_token() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.coach_athlete_generate_delivery_token()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_generate_delivery_token()
  TO coach_athlete_owner;

CREATE FUNCTION public.coach_athlete_claim_idempotency(
  p_actor_user_id uuid,
  p_operation text,
  p_idempotency_key text,
  p_request_hash bytea
)
RETURNS TABLE (
  replayed boolean,
  conflict boolean,
  result_code text,
  resource_id uuid
)
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_inserted integer;
  v_request_hash bytea;
  v_result_code text;
  v_resource_id uuid;
  v_completed_at timestamptz;
BEGIN
  IF p_actor_user_id IS DISTINCT FROM (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a)
     OR p_operation IS NULL OR p_operation = ''
     OR p_idempotency_key IS NULL OR char_length(p_idempotency_key) NOT BETWEEN 1 AND 200
     OR p_request_hash IS NULL OR octet_length(p_request_hash) <> 32 THEN
    RAISE EXCEPTION 'invalid_idempotency_envelope' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.operation_idempotency (
    actor_user_id, operation, idempotency_key, request_hash
  )
  VALUES (p_actor_user_id, p_operation, p_idempotency_key, p_request_hash)
  ON CONFLICT (actor_user_id, operation, idempotency_key) DO NOTHING;

  GET DIAGNOSTICS v_inserted = ROW_COUNT;
  IF v_inserted = 1 THEN
    RETURN QUERY SELECT false, false, NULL::text, NULL::uuid;
    RETURN;
  END IF;

  SELECT i.request_hash, i.result_code, i.resource_id, i.completed_at
    INTO v_request_hash, v_result_code, v_resource_id, v_completed_at
  FROM public.operation_idempotency AS i
  WHERE i.actor_user_id = p_actor_user_id
    AND i.operation = p_operation
    AND i.idempotency_key = p_idempotency_key
  FOR UPDATE;

  IF v_request_hash IS DISTINCT FROM p_request_hash THEN
    RETURN QUERY SELECT false, true, 'idempotency_conflict'::text, NULL::uuid;
    RETURN;
  END IF;

  IF v_completed_at IS NULL OR v_result_code IS NULL THEN
    -- A claim is always completed in the same transaction. A committed incomplete
    -- receipt is an invariant violation, not permission to repeat the operation.
    RAISE EXCEPTION 'incomplete_idempotency_receipt' USING ERRCODE = '55000';
  END IF;

  RETURN QUERY SELECT true, false, v_result_code, v_resource_id;
END
$function$;

GRANT CREATE ON SCHEMA public TO coach_athlete_owner;
GRANT coach_athlete_owner TO CURRENT_USER;
ALTER FUNCTION public.coach_athlete_claim_idempotency(uuid, text, text, bytea)
  OWNER TO coach_athlete_owner;
CREATE FUNCTION public.coach_athlete_complete_idempotency(
  p_actor_user_id uuid,
  p_operation text,
  p_idempotency_key text,
  p_result_code text,
  p_resource_id uuid DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_updated integer;
BEGIN
  IF p_actor_user_id IS DISTINCT FROM (SELECT a.user_id FROM public.coach_athlete_auth_context() AS a)
     OR p_result_code IS NULL OR p_result_code = '' THEN
    RAISE EXCEPTION 'invalid_idempotency_completion' USING ERRCODE = '22023';
  END IF;

  UPDATE public.operation_idempotency
  SET result_code = p_result_code,
      resource_id = p_resource_id,
      completed_at = now()
  WHERE actor_user_id = p_actor_user_id
    AND operation = p_operation
    AND idempotency_key = p_idempotency_key
    AND completed_at IS NULL;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'idempotency_claim_not_owned' USING ERRCODE = '55000';
  END IF;
END
$function$;

ALTER FUNCTION public.coach_athlete_complete_idempotency(uuid, text, text, text, uuid)
  OWNER TO coach_athlete_owner;

-- Normalize helper ACLs while the migration executor can SET ROLE to the
-- dedicated owner. PostgreSQL 16+ does not let the executor alter owner ACLs
-- after this temporary membership has been revoked.
SET ROLE coach_athlete_owner;
REVOKE ALL ON FUNCTION public.coach_athlete_claim_idempotency(uuid, text, text, bytea)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_claim_idempotency(uuid, text, text, bytea)
  TO coach_athlete_owner;
REVOKE ALL ON FUNCTION public.coach_athlete_complete_idempotency(uuid, text, text, text, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.coach_athlete_complete_idempotency(uuid, text, text, text, uuid)
  TO coach_athlete_owner;
RESET ROLE;

REVOKE coach_athlete_owner FROM CURRENT_USER;
REVOKE CREATE ON SCHEMA public FROM coach_athlete_owner;

DO $coach_athlete_helper_acl$
DECLARE
  v_function regprocedure;
BEGIN
  FOREACH v_function IN ARRAY ARRAY[
    'public.coach_athlete_auth_context()'::regprocedure,
    'public.coach_athlete_lock_customer(uuid,text)'::regprocedure,
    'public.coach_athlete_encrypt_delivery_secret(text)'::regprocedure,
    'public.coach_athlete_generate_delivery_token()'::regprocedure,
    'public.coach_athlete_claim_idempotency(uuid,text,text,bytea)'::regprocedure,
    'public.coach_athlete_complete_idempotency(uuid,text,text,text,uuid)'::regprocedure
  ] LOOP
    IF has_function_privilege('anon', v_function, 'EXECUTE')
       OR has_function_privilege('authenticated', v_function, 'EXECUTE')
       OR has_function_privilege('service_role', v_function, 'EXECUTE') THEN
      RAISE EXCEPTION 'Coach-Athlete internal helper unexpectedly executable by a client/service role: %', v_function;
    END IF;
    IF NOT has_function_privilege('coach_athlete_owner', v_function, 'EXECUTE') THEN
      RAISE EXCEPTION 'Coach-Athlete owner cannot execute its internal helper: %', v_function;
    END IF;
  END LOOP;

  -- The helper model above is the only protected-schema path for the function owner.
  IF has_schema_privilege('coach_athlete_owner', 'auth', 'USAGE')
     OR has_schema_privilege('coach_athlete_owner', 'extensions', 'USAGE')
     OR has_schema_privilege('coach_athlete_owner', 'vault', 'USAGE') THEN
    RAISE EXCEPTION 'coach_athlete_owner must not have USAGE on auth, extensions or vault';
  END IF;
END
$coach_athlete_helper_acl$;
