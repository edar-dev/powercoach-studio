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
  '00000000-0000-4000-8000-0000000000b2'::uuid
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
);

SELECT id, email, email_confirmed_at IS NOT NULL AS email_confirmed
FROM auth.users
WHERE id IN (
  '00000000-0000-4000-8000-0000000000a1'::uuid,
  '00000000-0000-4000-8000-0000000000b2'::uuid
)
ORDER BY id;
