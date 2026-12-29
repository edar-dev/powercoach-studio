-- FND-02 migration-derived catalog assertions.
-- Read-only: validates objects created/altered by the tracked migrations.
-- Platform-owned Supabase schemas and relations are intentionally not snapshot-pinned.

DO $fnd02$
DECLARE
  actual_names text[];
  expected_names text[] := ARRAY[
    'access_waitlist',
    'athlete_coach_blocks',
    'athlete_profiles',
    'billing_entitlements',
    'coach_athlete_audit_events',
    'coach_athlete_invitations',
    'coach_athlete_relationships',
    'coach_customer_athlete_mappings',
    'coach_entities',
    'coupon_requests',
    'in_app_notifications',
    'notification_outbox',
    'operation_idempotency',
    'promo_codes',
    'promo_redemptions'
  ];
  mismatch_count integer;
  missing_versions text[];
BEGIN
  SELECT array_agg(c.relname ORDER BY c.relname)
    INTO actual_names
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p');

  IF actual_names IS DISTINCT FROM expected_names THEN
    RAISE EXCEPTION 'FND-02 public table set mismatch: expected %, got %',
      expected_names, actual_names;
  END IF;

  -- Exact application-column contract derived from tracked migrations.
  WITH expected(table_name, column_name) AS (
    VALUES
      ('access_waitlist','id'),('access_waitlist','email'),('access_waitlist','email_normalized'),
      ('access_waitlist','name'),('access_waitlist','note'),('access_waitlist','status'),
      ('access_waitlist','created_at'),('access_waitlist','updated_at'),
      ('access_waitlist','reviewed_at'),('access_waitlist','reviewed_note'),
      ('billing_entitlements','user_id'),('billing_entitlements','plan'),
      ('billing_entitlements','stripe_customer_id'),('billing_entitlements','stripe_subscription_id'),
      ('billing_entitlements','status'),('billing_entitlements','current_period_end'),
      ('billing_entitlements','pro_until'),('billing_entitlements','updated_at'),
      ('billing_entitlements','billing_interval'),('billing_entitlements','price_amount_cents'),
      ('billing_entitlements','currency'),('billing_entitlements','entitlement_source'),
      ('billing_entitlements','promo_code_id'),
      ('coach_entities','user_id'),('coach_entities','type'),('coach_entities','id'),
      ('coach_entities','scope_id'),('coach_entities','payload'),('coach_entities','updated_at'),
      ('coach_entities','deleted'),
      ('coupon_requests','id'),('coupon_requests','user_id'),('coupon_requests','email'),
      ('coupon_requests','message'),('coupon_requests','status'),('coupon_requests','created_at'),
      ('coupon_requests','updated_at'),
      ('promo_codes','id'),('promo_codes','code'),('promo_codes','code_normalized'),
      ('promo_codes','plan'),('promo_codes','max_redemptions'),('promo_codes','redemption_count'),
      ('promo_codes','expires_at'),('promo_codes','note'),('promo_codes','active'),
      ('promo_codes','created_at'),
      ('athlete_profiles','id'),('athlete_profiles','user_id'),('athlete_profiles','created_at'),('athlete_profiles','updated_at'),
      ('athlete_coach_blocks','id'),('athlete_coach_blocks','athlete_profile_id'),('athlete_coach_blocks','coach_user_id'),('athlete_coach_blocks','created_at'),('athlete_coach_blocks','removed_at'),
      ('coach_customer_athlete_mappings','id'),('coach_customer_athlete_mappings','coach_user_id'),('coach_customer_athlete_mappings','customer_id'),('coach_customer_athlete_mappings','athlete_profile_id'),('coach_customer_athlete_mappings','created_at'),('coach_customer_athlete_mappings','archived_at'),('coach_customer_athlete_mappings','archived_by'),
      ('coach_athlete_invitations','id'),('coach_athlete_invitations','coach_user_id'),('coach_athlete_invitations','customer_id'),('coach_athlete_invitations','recipient_email'),('coach_athlete_invitations','recipient_email_normalized'),('coach_athlete_invitations','token_hash'),('coach_athlete_invitations','status'),('coach_athlete_invitations','message'),('coach_athlete_invitations','created_at'),('coach_athlete_invitations','expires_at'),('coach_athlete_invitations','responded_at'),('coach_athlete_invitations','revoked_at'),('coach_athlete_invitations','expired_at'),('coach_athlete_invitations','invalidated_at'),('coach_athlete_invitations','invalidated_reason'),
      ('coach_athlete_relationships','id'),('coach_athlete_relationships','coach_user_id'),('coach_athlete_relationships','customer_id'),('coach_athlete_relationships','athlete_profile_id'),('coach_athlete_relationships','mapping_id'),('coach_athlete_relationships','invitation_id'),('coach_athlete_relationships','status'),('coach_athlete_relationships','activated_at'),('coach_athlete_relationships','revoked_at'),('coach_athlete_relationships','revoked_by'),('coach_athlete_relationships','created_at'),
      ('coach_athlete_audit_events','id'),('coach_athlete_audit_events','event_id'),('coach_athlete_audit_events','actor_user_id'),('coach_athlete_audit_events','event_type'),('coach_athlete_audit_events','resource_type'),('coach_athlete_audit_events','resource_id'),('coach_athlete_audit_events','outcome'),('coach_athlete_audit_events','metadata'),('coach_athlete_audit_events','created_at'),
      ('operation_idempotency','actor_user_id'),('operation_idempotency','operation'),('operation_idempotency','idempotency_key'),('operation_idempotency','request_hash'),('operation_idempotency','result_code'),('operation_idempotency','resource_id'),('operation_idempotency','created_at'),('operation_idempotency','completed_at'),
      ('notification_outbox','id'),('notification_outbox','event_id'),('notification_outbox','channel'),('notification_outbox','resource_type'),('notification_outbox','resource_id'),('notification_outbox','template_key'),('notification_outbox','payload'),('notification_outbox','secret_payload_ciphertext'),('notification_outbox','secret_key_version'),('notification_outbox','status'),('notification_outbox','attempt_count'),('notification_outbox','next_attempt_at'),('notification_outbox','claimed_by'),('notification_outbox','lease_token'),('notification_outbox','lease_expires_at'),('notification_outbox','created_at'),('notification_outbox','sent_at'),('notification_outbox','last_error_code'),('notification_outbox','recipient_user_id'),('notification_outbox','failed_at'),
      ('in_app_notifications','id'),('in_app_notifications','recipient_user_id'),('in_app_notifications','event_id'),('in_app_notifications','template_key'),('in_app_notifications','template_version'),('in_app_notifications','resource_type'),('in_app_notifications','resource_id'),('in_app_notifications','presentation'),('in_app_notifications','created_at'),('in_app_notifications','read_at'),
      ('promo_redemptions','id'),('promo_redemptions','promo_code_id'),
      ('promo_redemptions','user_id'),('promo_redemptions','redeemed_at')
  ),
  actual AS (
    SELECT table_name, column_name
    FROM information_schema.columns
    WHERE table_schema = 'public'
  ),
  differences AS (
    (SELECT * FROM expected EXCEPT SELECT * FROM actual)
    UNION ALL
    (SELECT * FROM actual EXCEPT SELECT * FROM expected)
  )
  SELECT count(*) INTO mismatch_count FROM differences;

  IF mismatch_count <> 0 THEN
    RAISE EXCEPTION 'FND-02 public application column contract mismatch: % differences',
      mismatch_count;
  END IF;

  -- All application tables are protected by row-level security.
  SELECT count(*) INTO mismatch_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relname = ANY(expected_names)
    AND c.relrowsecurity;

  IF mismatch_count <> cardinality(expected_names) THEN
    RAISE EXCEPTION 'FND-02 expected RLS enabled on all public application tables; found %',
      mismatch_count;
  END IF;

  -- Migration ledger must contain exactly the tracked migration baseline.
  WITH expected(version) AS (
    VALUES
      ('20260709143000'),('20260716220000'),('20260719220000'),
      ('20260808220000'),('20261003200000'),('20261012120000'),
      ('20261020122505'),('20261225120000'),('20261225130000'),
      ('20261225140000'),('20261225150000'),('20261225160000'),('20261225170000'),
      ('20261229120000')
  ),
  actual AS (
    SELECT version::text FROM supabase_migrations.schema_migrations
  ),
  differences AS (
    (SELECT version FROM expected EXCEPT SELECT version FROM actual)
    UNION ALL
    (SELECT version FROM actual EXCEPT SELECT version FROM expected)
  )
  SELECT array_agg(version ORDER BY version) INTO missing_versions FROM differences;

  IF missing_versions IS NOT NULL THEN
    RAISE EXCEPTION 'FND-02 migration ledger differs from tracked baseline: %',
      missing_versions;
  END IF;

  -- Migration-defined indexes whose names encode explicit access paths/uniqueness.
  IF EXISTS (
    SELECT required.index_name
    FROM (VALUES
      ('billing_entitlements_stripe_customer_id_idx'),
      ('billing_entitlements_stripe_subscription_id_idx'),
      ('promo_codes_code_normalized_idx'),
      ('promo_redemptions_user_id_idx'),
      ('coupon_requests_user_id_idx'),
      ('coupon_requests_one_pending_per_user_idx'),
      ('coach_entities_user_type_idx'),
      ('coach_entities_user_updated_at_idx'),
      ('coach_entities_user_payload_customer_id_idx'),
      ('access_waitlist_status_created_idx'),
      ('access_waitlist_one_pending_per_email_idx'),
      ('athlete_coach_blocks_one_active_pair_idx'),
      ('coach_customer_athlete_mappings_one_active_coach_athlete_idx'),
      ('coach_athlete_invitations_one_pending_per_coach_customer_idx'),
      ('coach_athlete_invitations_recipient_status_expiry_idx'),
      ('coach_athlete_invitations_coach_created_idx'),
      ('coach_athlete_relationships_one_active_per_athlete_idx'),
      ('coach_athlete_relationships_coach_created_idx'),
      ('notification_outbox_pending_due_idx'),
      ('notification_outbox_worker_due_idx'),
      ('notification_outbox_claimed_lease_idx'),
      ('notification_outbox_resource_idx'),
      ('coach_athlete_invitations_pending_expiry_idx'),
      ('in_app_notifications_recipient_created_idx')
    ) AS required(index_name)
    LEFT JOIN pg_class idx ON idx.relname = required.index_name
      AND idx.relkind = 'i'
    LEFT JOIN pg_namespace n ON n.oid = idx.relnamespace
      AND n.nspname = 'public'
    WHERE idx.oid IS NULL OR n.oid IS NULL
  ) THEN
    RAISE EXCEPTION 'FND-02 one or more migration-defined application indexes are missing';
  END IF;

  -- Generated normalization columns must remain stored generated columns.
  IF NOT EXISTS (
    SELECT 1 FROM pg_attribute a
    JOIN pg_class c ON c.oid = a.attrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname='public' AND c.relname='access_waitlist'
      AND a.attname='email_normalized' AND a.attgenerated='s'
      AND NOT a.attisdropped
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_attribute a
    JOIN pg_class c ON c.oid = a.attrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname='public' AND c.relname='promo_codes'
      AND a.attname='code_normalized' AND a.attgenerated='s'
      AND NOT a.attisdropped
  ) THEN
    RAISE EXCEPTION 'FND-02 generated normalization column contract mismatch';
  END IF;

  -- The approved final CoachEntity type constraint includes customerMaximal,
  -- and must not reintroduce the removed exerciseRecord type.
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint c
    WHERE c.conrelid='public.coach_entities'::regclass
      AND c.conname='coach_entities_type_check'
      AND pg_get_constraintdef(c.oid) LIKE '%customerMaximal%'
      AND pg_get_constraintdef(c.oid) NOT LIKE '%exerciseRecord%'
  ) THEN
    RAISE EXCEPTION 'FND-02 coach_entities_type_check does not match the approved migration contract';
  END IF;

  -- The composite identity remains (user_id, type, id).
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint c
    WHERE c.conrelid='public.coach_entities'::regclass
      AND c.contype='p'
      AND pg_get_constraintdef(c.oid) LIKE 'PRIMARY KEY (user_id, type, id)%'
  ) THEN
    RAISE EXCEPTION 'FND-02 coach_entities primary key mismatch';
  END IF;

  -- CA-09: one notification per recipient and event, an explicit terminal failure state
  -- and the two lifecycle event triggers.
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint c
    WHERE c.conrelid='public.in_app_notifications'::regclass
      AND c.contype='u'
      AND pg_get_constraintdef(c.oid) = 'UNIQUE (recipient_user_id, event_id)'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint c
    WHERE c.conrelid='public.notification_outbox'::regclass
      AND c.conname='notification_outbox_status_check'
      AND pg_get_constraintdef(c.oid) LIKE '%pending%claimed%sent%cancelled%failed%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_constraint c
    WHERE c.conrelid='public.notification_outbox'::regclass
      AND c.conname='notification_outbox_failed_check'
  ) OR (
    SELECT array_agg(t.tgname::text ORDER BY t.tgname) FROM pg_trigger t
    WHERE t.tgrelid='public.coach_athlete_invitations'::regclass
      AND NOT t.tgisinternal AND t.tgenabled='O'
  ) IS DISTINCT FROM ARRAY['coach_athlete_invitations_created_event',
                           'coach_athlete_invitations_immutable_fields',
                           'coach_athlete_invitations_terminal_event'] THEN
    RAISE EXCEPTION 'FND-02 CA-09 inbox uniqueness, failed state or lifecycle trigger contract mismatch';
  END IF;

  RAISE NOTICE 'FND-02 PASS: application table/column set, RLS flags, migration ledger, required indexes, generated columns and CoachEntity constraints match tracked migrations';
END
$fnd02$;
