-- FND-02 migration-derived catalog assertions.
-- Read-only: validates objects created/altered by the seven tracked migrations.
-- Platform-owned Supabase schemas and relations are intentionally not snapshot-pinned.

DO $fnd02$
DECLARE
  actual_names text[];
  expected_names text[] := ARRAY[
    'access_waitlist',
    'billing_entitlements',
    'coach_entities',
    'coupon_requests',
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

  -- All six application tables are protected by row-level security.
  SELECT count(*) INTO mismatch_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relname = ANY(expected_names)
    AND c.relrowsecurity;

  IF mismatch_count <> cardinality(expected_names) THEN
    RAISE EXCEPTION 'FND-02 expected RLS enabled on all six public application tables; found %',
      mismatch_count;
  END IF;

  -- Migration ledger must contain exactly the tracked seven-version baseline.
  WITH expected(version) AS (
    VALUES
      ('20260709143000'),('20260716220000'),('20260719220000'),
      ('20260808220000'),('20261003200000'),('20261012120000'),
      ('20261020122505')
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
      ('access_waitlist_one_pending_per_email_idx')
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

  RAISE NOTICE 'FND-02 PASS: application table/column set, RLS flags, migration ledger, required indexes, generated columns and CoachEntity constraints match tracked migrations';
END
$fnd02$;
