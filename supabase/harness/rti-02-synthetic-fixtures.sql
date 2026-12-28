-- RTI-02 synthetic fixtures. Local disposable stack only.
-- Deterministic UUIDs and example.test emails. No production or copied rows.
-- Applied after catalog capture so the migration fingerprint stays schema-only.

DO $$
BEGIN
  IF current_setting('server_version_num')::int < 170000 THEN
    RAISE EXCEPTION 'RTI-02 fixtures require PostgreSQL major 17';
  END IF;
END
$$;

DELETE FROM auth.users
WHERE id IN (
  '00000000-0000-4000-8000-0000000000a1'::uuid,
  '00000000-0000-4000-8000-0000000000b2'::uuid,
  '00000000-0000-4000-8000-0000000000c3'::uuid,
  '00000000-0000-4000-8000-0000000000d4'::uuid,
  '00000000-0000-4000-8000-0000000000e5'::uuid
);

INSERT INTO auth.users (
  instance_id,
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  created_at,
  updated_at,
  raw_app_meta_data,
  raw_user_meta_data,
  is_super_admin
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-4000-8000-0000000000a1',
  'authenticated',
  'authenticated',
  'rti02.coach.a@example.test',
  crypt('rti02-local-only-a', gen_salt('bf')),
  timezone('utc', now()),
  timezone('utc', now()),
  timezone('utc', now()),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  false
),
(
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-4000-8000-0000000000b2',
  'authenticated',
  'authenticated',
  'rti02.coach.b@example.test',
  crypt('rti02-local-only-b', gen_salt('bf')),
  timezone('utc', now()),
  timezone('utc', now()),
  timezone('utc', now()),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  false
),
(
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-4000-8000-0000000000c3',
  'authenticated',
  'authenticated',
  'rti02.coach.c@example.test',
  crypt('rti02-local-only-c', gen_salt('bf')),
  timezone('utc', now()),
  timezone('utc', now()),
  timezone('utc', now()),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  false
),
(
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-4000-8000-0000000000d4',
  'authenticated',
  'authenticated',
  'rti02.athlete.d@example.test',
  crypt('rti02-local-only-d', gen_salt('bf')),
  timezone('utc', now()),
  timezone('utc', now()),
  timezone('utc', now()),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  false
),
(
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-4000-8000-0000000000e5',
  'authenticated',
  'authenticated',
  'rti02.athlete.e@example.test',
  crypt('rti02-local-only-e', gen_salt('bf')),
  timezone('utc', now()),
  timezone('utc', now()),
  timezone('utc', now()),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{}'::jsonb,
  false
);

INSERT INTO public.coach_entities (user_id, type, id, scope_id, payload, deleted)
VALUES
  ('00000000-0000-4000-8000-0000000000a1','customer','rti02-customer-a','',
   '{"id":"rti02-customer-a","name":"RTI-02 Customer A","isArchived":false}'::jsonb,false),
  ('00000000-0000-4000-8000-0000000000b2','customer','rti02-customer-b','',
   '{"id":"rti02-customer-b","name":"RTI-02 Customer B","isArchived":false}'::jsonb,false),
  ('00000000-0000-4000-8000-0000000000c3','customer','rti02-customer-c','',
   '{"id":"rti02-customer-c","name":"RTI-02 Customer C","isArchived":false}'::jsonb,false);

DO $vault_fixture$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM vault.decrypted_secrets WHERE name='coach_athlete_outbox_v1'
  ) THEN
    PERFORM vault.create_secret(
      'rti02-local-only-coach-athlete-outbox-key',
      'coach_athlete_outbox_v1',
      'Synthetic key for disposable RTI-02 Coach-Athlete tests only'
    );
  END IF;
END
$vault_fixture$;

SELECT id, email, email_confirmed_at IS NOT NULL AS email_confirmed
FROM auth.users
WHERE id IN (
  '00000000-0000-4000-8000-0000000000a1'::uuid,
  '00000000-0000-4000-8000-0000000000b2'::uuid,
  '00000000-0000-4000-8000-0000000000c3'::uuid,
  '00000000-0000-4000-8000-0000000000d4'::uuid,
  '00000000-0000-4000-8000-0000000000e5'::uuid
)
ORDER BY id;
