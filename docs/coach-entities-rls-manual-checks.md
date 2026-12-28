# Manual / CI-adjacent RLS assertions for `public.coach_entities`

This is a manual review recipe, not an executable pgTAP suite. Automated Coach entity RLS probes are maintained in `supabase/harness/rti-02-fnd03-security-assertions.sql`.

## Preconditions

1. Apply migrations including `20261003200000_coach_entities.sql`.
2. Create Auth users A and B (or use existing test users).
3. Set `request.jwt.claim.sub` with `set_config` for each role switch.

## Checks

As authenticated user A, insert a row owned by A and verify A can read it. Attempt to insert a row with B's `user_id`; the RLS WITH CHECK must reject it.

Switch to authenticated user B. Verify B cannot read, update or delete A's row.

As anon, verify there is no direct table access.

The application Customer delete path is a soft delete (`deleted = true`), not a hard DELETE. The existing policy still allows an owner to hard-delete their own row; this is a separately observed baseline and is not changed by the Coach–Athlete migrations.
