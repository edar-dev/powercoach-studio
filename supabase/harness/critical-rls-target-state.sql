-- Critical RLS disposable target state.
-- Local disposable runtime only. Not a production migration.
-- Applies only the approved security changes. Does not enable FORCE RLS.
-- Does not change indexes, constraints, dependent tables, or row contents.

DO $$
BEGIN
  IF to_regclass('public.custom_exercises') IS NULL
     OR to_regclass('public.audit_events') IS NULL
     OR to_regclass('public.idempotency_records') IS NULL THEN
    RAISE EXCEPTION 'Critical RLS target state requires the disposable baseline fixture';
  END IF;
END
$$;

ALTER TABLE public.custom_exercises ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.idempotency_records ENABLE ROW LEVEL SECURITY;

REVOKE ALL PRIVILEGES ON TABLE public.custom_exercises FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.audit_events FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.idempotency_records FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.custom_exercises TO authenticated;

CREATE POLICY custom_exercises_owner_access
  ON public.custom_exercises
  FOR ALL
  TO authenticated
  USING ((select auth.uid()) = user_id)
  WITH CHECK ((select auth.uid()) = user_id);
