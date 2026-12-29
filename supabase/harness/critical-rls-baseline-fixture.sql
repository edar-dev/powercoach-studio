-- Critical RLS disposable baseline fixture.
-- Local disposable runtime only. Not a production migration.
-- Reproduces the 2026-12-28 hosted catalog observation for the three Critical
-- tables and the dependent objects required to test their foreign keys.
-- Synthetic rows only. Hosted row contents were never read and are not copied.
-- customers remaining columns are not documented in the repository catalog, so
-- this fixture creates only the documented identity columns required by the FK.

DO $$
BEGIN
  IF current_setting('server_version_num')::int < 170000 THEN
    RAISE EXCEPTION 'Critical RLS fixture requires PostgreSQL major 17';
  END IF;
  IF to_regclass('public.custom_exercises') IS NOT NULL
     OR to_regclass('public.audit_events') IS NOT NULL
     OR to_regclass('public.idempotency_records') IS NOT NULL
     OR to_regclass('public.customer_exercise_records') IS NOT NULL
     OR to_regclass('public.customers') IS NOT NULL THEN
    RAISE EXCEPTION 'Critical RLS fixture refused: a target or dependent table already exists';
  END IF;
END
$$;

-- Hosted handle_updated_at() body beyond the observed assignment is not
-- documented. This disposable reconstruction sets updated_at from pg_catalog.now().
CREATE FUNCTION public.handle_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = pg_catalog.now();
  RETURN NEW;
END;
$$;

-- Documented customers identity only. Remaining hosted columns are a recorded gap.
CREATE TABLE public.customers (
  id uuid NOT NULL,
  user_id uuid NOT NULL,
  CONSTRAINT customers_pkey PRIMARY KEY (id),
  CONSTRAINT customers_user_id_fkey FOREIGN KEY (user_id)
    REFERENCES auth.users(id) ON DELETE CASCADE
);

CREATE TABLE public.custom_exercises (
  id uuid NOT NULL,
  user_id uuid NOT NULL,
  name text NOT NULL,
  description text NULL,
  parent_id uuid NULL,
  sort_order integer NULL,
  created_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL,
  is_mobility boolean NOT NULL DEFAULT false,
  row_version integer NOT NULL DEFAULT 0,
  CONSTRAINT custom_exercises_pkey PRIMARY KEY (id),
  CONSTRAINT custom_exercises_parent_id_fkey FOREIGN KEY (parent_id)
    REFERENCES public.custom_exercises(id) ON DELETE RESTRICT
);

CREATE INDEX custom_exercises_parent_id_idx ON public.custom_exercises (parent_id);
CREATE INDEX custom_exercises_user_id_idx ON public.custom_exercises (user_id);

CREATE TABLE public.audit_events (
  id uuid NOT NULL,
  user_id uuid NULL,
  entity_type varchar(64) NOT NULL,
  entity_id uuid NULL,
  action varchar(32) NOT NULL,
  occurred_at_utc timestamptz NOT NULL,
  CONSTRAINT audit_events_pkey PRIMARY KEY (id)
);

CREATE INDEX audit_events_occurred_at_utc_idx ON public.audit_events (occurred_at_utc);
CREATE INDEX audit_events_user_id_occurred_at_utc_idx
  ON public.audit_events (user_id, occurred_at_utc);

CREATE TABLE public.idempotency_records (
  id uuid NOT NULL,
  user_id uuid NOT NULL,
  client_key varchar(128) NOT NULL,
  scope varchar(64) NOT NULL,
  resource_id uuid NOT NULL,
  created_at timestamptz NOT NULL,
  CONSTRAINT idempotency_records_pkey PRIMARY KEY (id)
);

CREATE INDEX idempotency_records_created_at_idx ON public.idempotency_records (created_at);
CREATE UNIQUE INDEX idempotency_records_user_id_client_key_scope_uidx
  ON public.idempotency_records (user_id, client_key, scope);

CREATE TABLE public.customer_exercise_records (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  customer_id uuid NOT NULL,
  user_id uuid NOT NULL,
  custom_exercise_id uuid NOT NULL,
  value numeric(12,4) NOT NULL,
  unit text NOT NULL DEFAULT '',
  recorded_at date NOT NULL,
  note text NULL,
  created_at timestamptz NULL DEFAULT now(),
  updated_at timestamptz NULL DEFAULT now(),
  row_version integer NOT NULL,
  CONSTRAINT customer_exercise_records_pkey PRIMARY KEY (id),
  CONSTRAINT customer_exercise_records_customer_id_fkey FOREIGN KEY (customer_id)
    REFERENCES public.customers(id) ON DELETE CASCADE,
  CONSTRAINT customer_exercise_records_user_id_fkey FOREIGN KEY (user_id)
    REFERENCES auth.users(id) ON DELETE CASCADE,
  CONSTRAINT customer_exercise_records_custom_exercise_id_fkey FOREIGN KEY (custom_exercise_id)
    REFERENCES public.custom_exercises(id) ON DELETE RESTRICT
);

CREATE INDEX customer_exercise_records_custom_exercise_id_idx
  ON public.customer_exercise_records (custom_exercise_id);
CREATE INDEX customer_exercise_records_customer_id_idx
  ON public.customer_exercise_records (customer_id);
CREATE INDEX customer_exercise_records_recorded_at_idx
  ON public.customer_exercise_records (recorded_at);
CREATE INDEX customer_exercise_records_user_id_idx
  ON public.customer_exercise_records (user_id);

CREATE TRIGGER set_customer_exercise_records_updated_at
  BEFORE UPDATE ON public.customer_exercise_records
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_updated_at();

ALTER TABLE public.customer_exercise_records ENABLE ROW LEVEL SECURITY;
-- Hosted policy name and exact command list were not supplied. The disposable
-- reconstruction enforces the observed owner predicate auth.uid() = user_id.
CREATE POLICY customer_exercise_records_owner_access
  ON public.customer_exercise_records
  FOR ALL
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

ALTER TABLE public.customers OWNER TO postgres;
ALTER TABLE public.custom_exercises OWNER TO postgres;
ALTER TABLE public.audit_events OWNER TO postgres;
ALTER TABLE public.idempotency_records OWNER TO postgres;
ALTER TABLE public.customer_exercise_records OWNER TO postgres;
ALTER FUNCTION public.handle_updated_at() OWNER TO postgres;

-- Observed Critical baseline: RLS disabled, no policies, broad API-role grants.
ALTER TABLE public.custom_exercises DISABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_events DISABLE ROW LEVEL SECURITY;
ALTER TABLE public.idempotency_records DISABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_exercises NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.audit_events NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.idempotency_records NO FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.custom_exercises FROM PUBLIC;
REVOKE ALL ON TABLE public.audit_events FROM PUBLIC;
REVOKE ALL ON TABLE public.idempotency_records FROM PUBLIC;

GRANT ALL ON TABLE public.custom_exercises TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.audit_events TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.idempotency_records TO anon, authenticated, service_role;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.customer_exercise_records TO authenticated;
GRANT ALL ON TABLE public.customer_exercise_records TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.customers TO authenticated;
GRANT ALL ON TABLE public.customers TO service_role;

-- Row fixtures are inserted by the verification runner after synthetic GoTrue
-- users exist, so JWT tests use real Auth identities. Hosted rows are not copied.
