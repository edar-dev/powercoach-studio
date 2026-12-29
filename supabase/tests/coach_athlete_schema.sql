BEGIN;
SELECT plan(21);

SELECT has_table('public', 'athlete_profiles', '[AC-ID-01] Auth-linked AthleteProfile table exists');
SELECT has_table('public', 'coach_customer_athlete_mappings', '[AC-MAP-01] Coach/Customer/Athlete mapping table exists');
SELECT has_table('public', 'athlete_coach_blocks', '[AC-BLOCK-01] Athlete-controlled block table exists');
SELECT has_table('public', 'coach_athlete_invitations', '[AC-INV-01] invite-first invitation table exists');
SELECT has_table('public', 'coach_athlete_relationships', '[AC-INV-08] relationship provenance table exists');
SELECT has_table('public', 'coach_athlete_audit_events', '[RTI §3.5] dedicated audit table exists');
SELECT has_table('public', 'operation_idempotency', '[AC-IDEM-01] dedicated idempotency table exists');
SELECT has_table('public', 'notification_outbox', '[AC-INV-03] server-only notification outbox exists');

SELECT ok(
  (SELECT attnotnull FROM pg_attribute
   WHERE attrelid='public.athlete_profiles'::regclass AND attname='user_id' AND NOT attisdropped)
  AND EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.athlete_profiles'::regclass AND contype='u'
      AND pg_get_constraintdef(oid) LIKE 'UNIQUE (user_id)%'
  ),
  '[AC-ID-01,ID-003] AthleteProfile Auth link is NOT NULL and unique'
);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_constraint
          WHERE conrelid='public.coach_customer_athlete_mappings'::regclass
            AND conname='coach_customer_athlete_mappings_coach_customer_key')
  AND EXISTS (SELECT 1 FROM pg_index
              WHERE indexrelid='public.coach_customer_athlete_mappings_one_active_coach_athlete_idx'::regclass
                AND indisunique AND indpred IS NOT NULL),
  '[AC-MAP-01,AC-MAP-02] mapping history and active Coach/Athlete cardinality are enforced'
);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_attribute
          WHERE attrelid='public.coach_athlete_invitations'::regclass
            AND attname='recipient_email_normalized' AND attgenerated='s' AND NOT attisdropped),
  '[INV-014] invitation normalized recipient is a stored generated column'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.coach_athlete_invitations'::regclass
      AND contype='f'
      AND confrelid IN ('public.athlete_profiles'::regclass,
                        'public.coach_customer_athlete_mappings'::regclass)
  ),
  '[AC-INV-01,ID-016] Pending invitation has no AthleteProfile or mapping foreign key'
);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_constraint
          WHERE conrelid='public.coach_athlete_invitations'::regclass
            AND conname='coach_athlete_invitations_state_timestamps_check')
  AND EXISTS (SELECT 1 FROM pg_index
              WHERE indexrelid='public.coach_athlete_invitations_one_pending_per_coach_customer_idx'::regclass
                AND indisunique AND indpred IS NOT NULL),
  '[AC-INV-02,INV-009] invitation terminal state and one-Pending-per-Coach/Customer constraints exist'
);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_constraint
          WHERE conrelid='public.coach_athlete_relationships'::regclass
            AND conname='coach_athlete_relationships_mapping_fk')
  AND EXISTS (SELECT 1 FROM pg_constraint
              WHERE conrelid='public.coach_athlete_relationships'::regclass
                AND conname='coach_athlete_relationships_invitation_fk')
  AND EXISTS (SELECT 1 FROM pg_index
              WHERE indexrelid='public.coach_athlete_relationships_one_active_per_athlete_idx'::regclass
                AND indisunique AND indpred IS NOT NULL),
  '[AC-INV-08,AC-INV-09] relationship has composite mapping/invitation provenance and one-active-per-Athlete constraint'
);

SELECT ok(
  (SELECT count(*) = 8
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public'
     AND c.relname IN ('athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
                       'coach_athlete_invitations','coach_athlete_relationships',
                       'coach_athlete_audit_events','operation_idempotency','notification_outbox')
     AND c.relrowsecurity AND c.relforcerowsecurity),
  '[SEC-001,ID-033] all eight Coach-Athlete tables enable and force RLS'
);

SELECT ok(
  NOT has_table_privilege('anon','public.athlete_profiles','SELECT')
  AND NOT has_table_privilege('authenticated','public.athlete_profiles','SELECT')
  AND NOT has_table_privilege('authenticated','public.coach_athlete_invitations','SELECT')
  AND NOT has_table_privilege('authenticated','public.operation_idempotency','INSERT')
  AND NOT has_table_privilege('authenticated','public.notification_outbox','SELECT'),
  '[SEC-008,ID-033] anon and authenticated have no direct privileges on protected lifecycle tables'
);

SELECT ok(
  has_table_privilege('coach_athlete_owner','public.athlete_profiles','SELECT')
  AND has_table_privilege('coach_athlete_owner','public.coach_athlete_invitations','UPDATE')
  AND has_table_privilege('coach_athlete_owner','public.notification_outbox','UPDATE')
  AND NOT has_table_privilege('coach_athlete_owner','public.coach_athlete_audit_events','UPDATE'),
  '[SEC-005] function owner has least-privilege table grants and audit is append-only'
);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_index
          WHERE indexrelid='public.athlete_coach_blocks_one_active_pair_idx'::regclass
            AND indisunique AND indpred IS NOT NULL)
  AND EXISTS (SELECT 1 FROM pg_constraint
              WHERE conrelid='public.athlete_coach_blocks'::regclass
                AND conname='athlete_coach_blocks_removed_at_reserved_check'),
  '[AC-BLOCK-06] block pair is unique and unblock remains disabled'
);

SELECT ok(
  EXISTS (SELECT 1 FROM pg_constraint
          WHERE conrelid='public.operation_idempotency'::regclass
            AND contype='p'
            AND pg_get_constraintdef(oid) LIKE 'PRIMARY KEY (actor_user_id, operation, idempotency_key)%'),
  '[AC-IDEM-01] idempotency key scope is actor plus operation plus key'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_attribute
    WHERE attrelid='public.notification_outbox'::regclass
      AND attname IN ('recipient_email','raw_token','token')
      AND NOT attisdropped
  )
  AND EXISTS (SELECT 1 FROM pg_attribute
              WHERE attrelid='public.notification_outbox'::regclass
                AND attname='secret_payload_ciphertext' AND NOT attisdropped),
  '[AC-INV-03] outbox stores encrypted secret material without duplicated recipient or raw token columns'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1 FROM pg_policy p
    JOIN pg_class c ON c.oid=p.polrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public'
      AND c.relname IN ('athlete_profiles','coach_customer_athlete_mappings','athlete_coach_blocks',
                        'coach_athlete_invitations','coach_athlete_relationships',
                        'coach_athlete_audit_events','operation_idempotency','notification_outbox')
      AND p.polcmd <> '*'
      AND NOT (c.relname = 'notification_outbox'
               AND p.polname IN ('notification_outbox_worker_select', 'notification_outbox_worker_update')
               AND p.polroles = ARRAY[(SELECT oid FROM pg_roles WHERE rolname = 'coach_athlete_worker')])
  ),
  '[SEC-008,CA09-T12] table policies are function-owner-only ALL policies plus the two CA-09 worker outbox policies'
);

SELECT * FROM finish();
ROLLBACK;
