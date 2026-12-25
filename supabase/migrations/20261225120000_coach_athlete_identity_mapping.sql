-- RTI-03: Auth-linked Athlete identity, Coach/Customer mapping and block history.
-- Additive only. Existing Coach persistence, normalized legacy tables and Critical RLS
-- tables are intentionally untouched. This migration is validated only by the
-- disposable RTI-02 local runtime; it must never be applied to hosted Supabase here.

DO $role$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_roles WHERE rolname = 'coach_athlete_owner') THEN
    CREATE ROLE coach_athlete_owner NOLOGIN NOBYPASSRLS;
  END IF;
END
$role$;

ALTER ROLE coach_athlete_owner NOLOGIN NOBYPASSRLS;

CREATE TABLE public.athlete_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.athlete_profiles IS
  'Coach-Athlete identity shell. Auth user ID is the only identity anchor; no email matching.';

CREATE TABLE public.coach_customer_athlete_mappings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  coach_user_id uuid NOT NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  customer_id text NOT NULL,
  athlete_profile_id uuid NOT NULL
    REFERENCES public.athlete_profiles(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  archived_at timestamptz NULL,
  archived_by uuid NULL,
  CONSTRAINT coach_customer_athlete_mappings_coach_customer_key
    UNIQUE (coach_user_id, customer_id),
  CONSTRAINT coach_customer_athlete_mappings_relationship_target_key
    UNIQUE (id, coach_user_id, customer_id, athlete_profile_id),
  CONSTRAINT coach_customer_athlete_mappings_archive_actor_check
    CHECK ((archived_at IS NULL AND archived_by IS NULL)
        OR (archived_at IS NOT NULL AND archived_by IS NOT NULL))
);

CREATE UNIQUE INDEX coach_customer_athlete_mappings_one_active_coach_athlete_idx
  ON public.coach_customer_athlete_mappings (coach_user_id, athlete_profile_id)
  WHERE archived_at IS NULL;

COMMENT ON TABLE public.coach_customer_athlete_mappings IS
  'Immutable Coach/Customer/Athlete association history; only archive metadata is mutable.';

CREATE FUNCTION public.prevent_coach_athlete_mapping_identity_change()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.coach_user_id IS DISTINCT FROM OLD.coach_user_id
     OR NEW.customer_id IS DISTINCT FROM OLD.customer_id
     OR NEW.athlete_profile_id IS DISTINCT FROM OLD.athlete_profile_id
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'mapping_identity_immutable' USING ERRCODE = '23514';
  END IF;

  IF OLD.archived_at IS NOT NULL AND NEW.archived_at IS NULL THEN
    -- Reactivation is permitted only through the dedicated server RPC.
    IF current_user <> 'coach_athlete_owner' THEN
      RAISE EXCEPTION 'mapping_reactivation_not_authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END
$function$;

CREATE TRIGGER coach_customer_athlete_mappings_identity_immutable
BEFORE UPDATE ON public.coach_customer_athlete_mappings
FOR EACH ROW
EXECUTE FUNCTION public.prevent_coach_athlete_mapping_identity_change();

CREATE TABLE public.athlete_coach_blocks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  athlete_profile_id uuid NOT NULL
    REFERENCES public.athlete_profiles(id) ON DELETE RESTRICT,
  coach_user_id uuid NOT NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  removed_at timestamptz NULL,
  CONSTRAINT athlete_coach_blocks_removed_at_reserved_check
    CHECK (removed_at IS NULL)
);

CREATE UNIQUE INDEX athlete_coach_blocks_one_active_pair_idx
  ON public.athlete_coach_blocks (athlete_profile_id, coach_user_id)
  WHERE removed_at IS NULL;

COMMENT ON TABLE public.athlete_coach_blocks IS
  'Athlete-controlled block history. Unblock is intentionally not implemented; removed_at remains NULL.';

-- RLS is forced for every new identity/mapping table. Only the non-login function
-- owner receives an internal policy; user-facing access is through narrow RPCs.
ALTER TABLE public.athlete_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.athlete_profiles FORCE ROW LEVEL SECURITY;
ALTER TABLE public.coach_customer_athlete_mappings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coach_customer_athlete_mappings FORCE ROW LEVEL SECURITY;
ALTER TABLE public.athlete_coach_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.athlete_coach_blocks FORCE ROW LEVEL SECURITY;

CREATE POLICY athlete_profiles_function_owner_all
  ON public.athlete_profiles FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);
CREATE POLICY coach_customer_athlete_mappings_function_owner_all
  ON public.coach_customer_athlete_mappings FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);
CREATE POLICY athlete_coach_blocks_function_owner_all
  ON public.athlete_coach_blocks FOR ALL TO coach_athlete_owner
  USING (true) WITH CHECK (true);

REVOKE ALL ON public.athlete_profiles,
  public.coach_customer_athlete_mappings,
  public.athlete_coach_blocks
FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.athlete_profiles,
  public.coach_customer_athlete_mappings,
  public.athlete_coach_blocks
TO coach_athlete_owner;

REVOKE ALL ON FUNCTION public.prevent_coach_athlete_mapping_identity_change()
FROM PUBLIC, anon, authenticated, coach_athlete_owner;

-- The trigger executes as its owner (migration role), not as a caller. The trigger
-- function is not callable as an RPC and has no client EXECUTE grant.
