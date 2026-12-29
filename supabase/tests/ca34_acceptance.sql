-- CA34-ACCEPTANCE: CA-04 verified acceptance (PD-UX-04/06/07, ID-011..ID-022,
-- ID-030, INV-002..INV-011, INV-019, INV-022, INV-023). Synthetic fixtures only;
-- the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(32);

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8103-0000000000c1';
  c2 uuid := '00000000-0000-4000-8103-0000000000c2';
  c3 uuid := '00000000-0000-4000-8103-0000000000c3';
  v_profile uuid;
  v_mapping uuid;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca34.acc.coach1@example.test');
  PERFORM pg_temp.ca34_user(c2, 'ca34.acc.coach2@example.test');
  PERFORM pg_temp.ca34_user(c3, 'ca34.acc.coach3@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a1', 'ca34.acc.a1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a2', 'ca34.acc.a2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a3', 'ca34.acc.a3@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000b3', 'ca34.acc.someone.else@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a5', 'ca34.acc.a5@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a6', 'ca34.acc.a6@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a7', 'ca34.acc.a7@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a8', 'ca34.acc.a8@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000a9', 'ca34.acc.a9@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000aa', 'ca34.acc.aa@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000ab', 'ca34.acc.ab@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000ac', 'ca34.acc.ac@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000ad', 'ca34.acc.ad@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000ae', 'ca34.acc.ae@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8103-0000000000af', 'CA34.Acc.AF@Example.test');

  -- A1: first-time recipient with competing same-email invitations.
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-a1');
  PERFORM pg_temp.ca34_customer(c2, 'acc-c2-a1');
  PERFORM pg_temp.ca34_customer(c3, 'acc-c3-a1');
  PERFORM pg_temp.ca34_customer(c2, 'acc-c2-a1plus');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-a1', 'ca34.acc.a1@example.test', 'acc-tok-a1-c1');
  PERFORM pg_temp.ca34_invite(c2, 'acc-c2-a1', 'ca34.acc.a1@example.test', 'acc-tok-a1-c2');
  PERFORM pg_temp.ca34_invite(c3, 'acc-c3-a1', ' CA34.ACC.A1@example.test', 'acc-tok-a1-c3');
  PERFORM pg_temp.ca34_invite(c2, 'acc-c2-a1plus', 'ca34.acc.a1+other@example.test', 'acc-tok-a1-plus');

  -- A2: existing Auth-linked profile without an Active relationship.
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8103-0000000000a2');
  PERFORM pg_temp.ca34_customer(c2, 'acc-c2-a2');
  PERFORM pg_temp.ca34_invite(c2, 'acc-c2-a2', 'ca34.acc.a2@example.test', 'acc-tok-a2');

  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-a3');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-a3', 'ca34.acc.a3@example.test', 'acc-tok-a3');

  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-a5');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-a5', 'ca34.acc.a5@example.test', 'acc-tok-a5', interval '8 days');

  -- PD-UX-06 variants: soft delete, hard delete, ownership transfer, archive.
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-a6');
  PERFORM pg_temp.ca34_customer(c2, 'acc-c2-a6');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-a6', 'ca34.acc.a6@example.test', 'acc-tok-a6');
  PERFORM pg_temp.ca34_invite(c2, 'acc-c2-a6', 'ca34.acc.a6@example.test', 'acc-tok-a6-c2');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-a7');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-a7', 'ca34.acc.a7@example.test', 'acc-tok-a7');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-a8');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-a8', 'ca34.acc.a8@example.test', 'acc-tok-a8');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-a9');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-a9', 'ca34.acc.a9@example.test', 'acc-tok-a9');

  -- AA: linked profile already has an Active relationship with C1 (PD-UX-07).
  v_profile := pg_temp.ca34_profile('00000000-0000-4000-8103-0000000000aa');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-aa');
  v_mapping := pg_temp.ca34_mapping(c1, 'acc-c1-aa', v_profile);
  PERFORM pg_temp.ca34_relationship(c1, 'acc-c1-aa', v_profile, v_mapping, 'ca34.acc.aa@example.test');
  PERFORM pg_temp.ca34_customer(c2, 'acc-c2-aa');
  PERFORM pg_temp.ca34_customer(c3, 'acc-c3-aa');
  PERFORM pg_temp.ca34_invite(c2, 'acc-c2-aa', 'ca34.acc.aa@example.test', 'acc-tok-aa-c2');
  PERFORM pg_temp.ca34_invite(c3, 'acc-c3-aa', 'ca34.acc.aa@example.test', 'acc-tok-aa-c3');

  -- Self invitation.
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-self');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-self', 'ca34.acc.coach1@example.test', 'acc-tok-self');

  -- AB: exact archived mapping with a revoked historical relationship (ID-019).
  v_profile := pg_temp.ca34_profile('00000000-0000-4000-8103-0000000000ab');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-ab');
  v_mapping := pg_temp.ca34_mapping(c1, 'acc-c1-ab', v_profile, true);
  PERFORM pg_temp.ca34_relationship(c1, 'acc-c1-ab', v_profile, v_mapping, 'ca34.acc.ab@example.test', 'revoked');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-ab', 'ca34.acc.ab@example.test', 'acc-tok-ab');

  -- AC: Customer already mapped to a different Athlete (ID-020).
  v_profile := pg_temp.ca34_profile('00000000-0000-4000-8103-0000000000ad');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-ac');
  PERFORM pg_temp.ca34_mapping(c1, 'acc-c1-ac', v_profile, true);
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-ac', 'ca34.acc.ac@example.test', 'acc-tok-ac');

  -- AE: Coach already has a non-archived mapping to this Athlete via another Customer (ID-021).
  v_profile := pg_temp.ca34_profile('00000000-0000-4000-8103-0000000000ae');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-ae1');
  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-ae2');
  PERFORM pg_temp.ca34_mapping(c1, 'acc-c1-ae1', v_profile);
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-ae2', 'ca34.acc.ae@example.test', 'acc-tok-ae');

  PERFORM pg_temp.ca34_customer(c1, 'acc-c1-af');
  PERFORM pg_temp.ca34_invite(c1, 'acc-c1-af', ' ca34.acc.af@example.test', 'acc-tok-af');
END
$fixtures$;

CREATE FUNCTION pg_temp.inv_id(p_customer text) RETURNS uuid LANGUAGE sql AS $$
  SELECT id FROM public.coach_athlete_invitations WHERE customer_id = p_customer
  ORDER BY created_at DESC LIMIT 1
$$;

-- First-time successful acceptance (ID-012, AC-INV-08, INV-008) ------------------
SELECT pg_temp.ca34_snap('a1');
SELECT pg_temp.ca34_accept('a1', '00000000-0000-4000-8103-0000000000a1', pg_temp.inv_id('acc-c1-a1'), 'acc-tok-a1-c1', 'acc-k-a1');
SELECT is(pg_temp.ca34_code('a1'), 'accepted', '[ID-012,AC-INV-08] verified first-time recipient accepts');
SELECT ok(
  pg_temp.ca34_r('a1') ->> 'status' = 'active'
  AND (SELECT bool_and(k IN ('code','relationship_id','status')) FROM jsonb_object_keys(pg_temp.ca34_r('a1')) AS k),
  '[AC-INV-08,ID-034] success returns only the minimal relationship projection');
SELECT is((SELECT count(*) FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8103-0000000000a1'), 1::bigint,
  '[ID-012,AC-ID-01] exactly one AthleteProfile is created and linked to auth.uid()');
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.coach_athlete_relationships r
    JOIN public.coach_customer_athlete_mappings m ON m.id = r.mapping_id
    JOIN public.athlete_profiles ap ON ap.id = r.athlete_profile_id
    WHERE r.id = (pg_temp.ca34_r('a1') ->> 'relationship_id')::uuid
      AND r.status = 'active' AND r.invitation_id = pg_temp.inv_id('acc-c1-a1')
      AND r.coach_user_id = '00000000-0000-4000-8103-0000000000c1' AND r.customer_id = 'acc-c1-a1'
      AND m.archived_at IS NULL AND m.athlete_profile_id = ap.id
      AND ap.user_id = '00000000-0000-4000-8103-0000000000a1'),
  '[AC-INV-08,PD-UX-05] mapping and Active relationship are created for the exact Coach/Customer/Athlete tuple');
SELECT ok(
  (SELECT status = 'accepted' AND responded_at IS NOT NULL FROM public.coach_athlete_invitations WHERE id = pg_temp.inv_id('acc-c1-a1'))
  AND pg_temp.ca34_secret_count(pg_temp.inv_id('acc-c1-a1')) = 0,
  '[AC-INV-08,AC-INV-03] winner becomes Accepted and its delivery secret is cleared');
SELECT ok(
  (SELECT bool_and(status = 'invalidated' AND invalidated_reason = 'active_relationship_exists')
   FROM public.coach_athlete_invitations WHERE customer_id IN ('acc-c2-a1', 'acc-c3-a1'))
  AND pg_temp.ca34_secret_count(pg_temp.inv_id('acc-c2-a1')) = 0
  AND pg_temp.ca34_secret_count(pg_temp.inv_id('acc-c3-a1')) = 0,
  '[INV-008,PD-UX-04] every same-normalized-email competitor is Invalidated in the same transaction');
SELECT is((SELECT status FROM public.coach_athlete_invitations WHERE customer_id = 'acc-c2-a1plus'), 'pending',
  '[INV-019,AC-INV-09] a different normalized address is not grouped with the winner');
SELECT is(pg_temp.ca34_delta('a1'),
  pg_temp.ca34_expect('{"athlete_profiles":1,"mappings":1,"mappings_active":1,"relationships":1,"relationships_active":1,"invitations_pending":-3,"outbox":1,"outbox_with_secret":-3,"audit_events":1,"idempotency":1}'),
  '[AC-INV-08,AC-TX-01,D-2] success writes exactly one profile, mapping, relationship, outbox intent, audit and receipt plus group transitions');
SELECT ok(
  (SELECT count(*) = 1
          AND bool_and(o.channel = 'in_app' AND o.resource_type = 'relationship'
                       AND o.template_key = 'coach_athlete_invitation_accepted' AND o.status = 'pending'
                       AND o.payload = jsonb_build_object('relationship_id', o.resource_id)
                       AND o.secret_payload_ciphertext IS NULL AND o.secret_key_version IS NULL
                       AND position('@' IN o.payload::text) = 0
                       AND position('acc-tok' IN o.payload::text) = 0)
   FROM public.notification_outbox o
   WHERE o.resource_id = (pg_temp.ca34_r('a1') ->> 'relationship_id')::uuid)
  AND EXISTS (SELECT 1 FROM public.coach_athlete_audit_events a
              WHERE a.resource_id = (pg_temp.ca34_r('a1') ->> 'relationship_id')::uuid AND a.outcome = 'accepted'),
  '[D-2,D-06,Contract 5.4 step 12,RTI 6.4] success persists exactly one non-secret in-app relationship outbox intent and an audit event');
SELECT pg_temp.ca34_snap('a1-replay');
SELECT pg_temp.ca34_accept('a1-replay', '00000000-0000-4000-8103-0000000000a1', pg_temp.inv_id('acc-c1-a1'), 'acc-tok-a1-c1', 'acc-k-a1');
SELECT ok(
  pg_temp.ca34_code('a1-replay') = 'accepted'
  AND (pg_temp.ca34_r('a1-replay') ->> 'replayed')::boolean
  AND pg_temp.ca34_r('a1-replay') ->> 'relationship_id' = pg_temp.ca34_r('a1') ->> 'relationship_id'
  AND pg_temp.ca34_delta('a1-replay') = pg_temp.ca34_expect()
  AND (SELECT count(*) FROM public.notification_outbox o
       WHERE o.resource_id = (pg_temp.ca34_r('a1') ->> 'relationship_id')::uuid
         AND o.channel = 'in_app'
         AND o.template_key = 'coach_athlete_invitation_accepted') = 1,
  '[D-06,IDEM-001,ID-028] acceptance replay returns the same relationship and creates no second in-app intent');
SELECT is(
  (SELECT count(*)::int FROM public.notification_outbox
   WHERE template_key = 'coach_athlete_invitation_accepted' AND channel <> 'in_app'),
  0,
  '[D-06] no acceptance intent is stored on a channel other than in_app');

-- Existing profile reuse (ID-011) ---------------------------------------------------
SELECT pg_temp.ca34_snap('a2');
SELECT pg_temp.ca34_accept('a2', '00000000-0000-4000-8103-0000000000a2', pg_temp.inv_id('acc-c2-a2'), 'acc-tok-a2', 'acc-k-a2');
SELECT ok(
  pg_temp.ca34_code('a2') = 'accepted'
  AND (pg_temp.ca34_delta('a2') ->> 'athlete_profiles')::int = 0
  AND (SELECT m.athlete_profile_id FROM public.coach_customer_athlete_mappings m WHERE m.customer_id = 'acc-c2-a2')
      = (SELECT id FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8103-0000000000a2'),
  '[ID-011] an existing Auth-linked profile is reused; no duplicate profile');

-- Safe rejections with no writes (INV-003, token, ID-034) -----------------------------
SELECT pg_temp.ca34_snap('reject');
SELECT pg_temp.ca34_accept('mismatch', '00000000-0000-4000-8103-0000000000b3', pg_temp.inv_id('acc-c1-a3'), 'acc-tok-a3', 'acc-k-b3');
SELECT pg_temp.ca34_accept('badtoken', '00000000-0000-4000-8103-0000000000a3', pg_temp.inv_id('acc-c1-a3'), 'acc-tok-wrong', 'acc-k-a3-bad');
SELECT pg_temp.ca34_accept('missing', '00000000-0000-4000-8103-0000000000a3', '00000000-0000-4000-8103-00000000dead', 'acc-tok-a3', 'acc-k-a3-missing');
SELECT is(pg_temp.ca34_code('mismatch'), 'invitation_unavailable', '[INV-003,ID-015] a different verified email cannot accept even with the token');
SELECT is(pg_temp.ca34_code('badtoken'), 'invitation_unavailable', '[AC-INV-03] an invalid token is rejected');
SELECT ok(
  pg_temp.ca34_r('mismatch') = pg_temp.ca34_r('badtoken') AND pg_temp.ca34_r('badtoken') = pg_temp.ca34_r('missing')
  AND pg_temp.ca34_r('missing') = '{"code": "invitation_unavailable"}'::jsonb,
  '[ID-034] mismatch, bad token and unknown invitation are indistinguishable to the caller');
SELECT ok(
  pg_temp.ca34_delta('reject') = pg_temp.ca34_expect()
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.inv_id('acc-c1-a3')) = 'pending',
  '[INV-003,Contract 4.2] safe rejections write nothing anywhere and leave the invitation Pending');

-- Expired (INV-004, ID-030) --------------------------------------------------------------
SELECT pg_temp.ca34_snap('a5');
SELECT pg_temp.ca34_accept('a5', '00000000-0000-4000-8103-0000000000a5', pg_temp.inv_id('acc-c1-a5'), 'acc-tok-a5', 'acc-k-a5');
SELECT is(pg_temp.ca34_code('a5'), 'invitation_expired', '[INV-004,ID-030] expired invitation returns invitation_expired');
SELECT ok(
  pg_temp.ca34_delta('a5') = pg_temp.ca34_expect('{"invitations_pending":-1,"outbox":1,"outbox_with_secret":-1,"audit_events":1,"idempotency":1}')
  AND (SELECT status = 'expired' AND expired_at IS NOT NULL FROM public.coach_athlete_invitations WHERE id = pg_temp.inv_id('acc-c1-a5')),
  '[INV-004,ID-030] Expired is committed with secret cleared; no profile, mapping or relationship');

-- PD-UX-06 Customer unavailable (INV-022, ID-017, ID-018, AC-CUST-01) ----------------------
UPDATE public.coach_entities SET deleted = true WHERE user_id = '00000000-0000-4000-8103-0000000000c1' AND id = 'acc-c1-a6';
SELECT pg_temp.ca34_snap('a6');
SELECT pg_temp.ca34_accept('a6', '00000000-0000-4000-8103-0000000000a6', pg_temp.inv_id('acc-c1-a6'), 'acc-tok-a6', 'acc-k-a6');
SELECT is(pg_temp.ca34_code('a6'), 'customer_unavailable', '[INV-022,ID-017] soft-deleted Customer yields customer_unavailable');
SELECT ok(
  pg_temp.ca34_delta('a6')
    = pg_temp.ca34_expect('{"invitations_pending":-2,"outbox_with_secret":-2,"audit_events":1,"idempotency":1}')
  AND (SELECT bool_and(status = 'invalidated' AND invalidated_reason = 'customer_unavailable')
       FROM public.coach_athlete_invitations WHERE customer_id IN ('acc-c1-a6', 'acc-c2-a6'))
  AND NOT EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8103-0000000000a6'),
  '[INV-022,ID-017,AC-INV-06] same-email Pending group is Invalidated; no profile, mapping or relationship');
SELECT ok(
  EXISTS (SELECT 1 FROM public.coach_athlete_audit_events a
          WHERE a.resource_id = pg_temp.inv_id('acc-c1-a6') AND a.outcome = 'customer_unavailable'
            AND a.event_type = 'invitation_invalidated' AND a.resource_type = 'invitation'
            AND a.actor_user_id = '00000000-0000-4000-8103-0000000000a6' AND a.metadata = '{}'::jsonb),
  '[D-3,Contract 5.4 step 6] customer_unavailable commits one minimal audit event without email, token or Customer data');
DELETE FROM public.coach_entities WHERE user_id = '00000000-0000-4000-8103-0000000000c1' AND id = 'acc-c1-a7';
SELECT pg_temp.ca34_snap('a7');
SELECT pg_temp.ca34_accept('a7', '00000000-0000-4000-8103-0000000000a7', pg_temp.inv_id('acc-c1-a7'), 'acc-tok-a7', 'acc-k-a7');
SELECT ok(
  pg_temp.ca34_code('a7') = 'customer_unavailable'
  AND pg_temp.ca34_delta('a7')
      = pg_temp.ca34_expect('{"invitations_pending":-1,"outbox_with_secret":-1,"audit_events":1,"idempotency":1}')
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.inv_id('acc-c1-a7')) = 'invalidated',
  '[ID-017,ID-031] hard-deleted Customer: invitation preserved and Invalidated; no identity side effects');
DELETE FROM public.coach_entities WHERE user_id = '00000000-0000-4000-8103-0000000000c1' AND id = 'acc-c1-a8';
SELECT pg_temp.ca34_customer('00000000-0000-4000-8103-0000000000c3', 'acc-c1-a8');
SELECT pg_temp.ca34_snap('a8');
SELECT pg_temp.ca34_accept('a8', '00000000-0000-4000-8103-0000000000a8', pg_temp.inv_id('acc-c1-a8'), 'acc-tok-a8', 'acc-k-a8');
SELECT ok(
  pg_temp.ca34_code('a8') = 'customer_unavailable'
  AND pg_temp.ca34_delta('a8')
      = pg_temp.ca34_expect('{"invitations_pending":-1,"outbox_with_secret":-1,"audit_events":1,"idempotency":1}')
  AND NOT EXISTS (SELECT 1 FROM public.coach_athlete_invitations
                  WHERE coach_user_id = '00000000-0000-4000-8103-0000000000c3' AND customer_id = 'acc-c1-a8'),
  '[ID-018] ownership transfer invalidates; the new owner does not inherit the invitation');
UPDATE public.coach_entities SET payload = payload || '{"isArchived":true}'::jsonb
WHERE user_id = '00000000-0000-4000-8103-0000000000c1' AND id = 'acc-c1-a9';
SELECT pg_temp.ca34_accept('a9', '00000000-0000-4000-8103-0000000000a9', pg_temp.inv_id('acc-c1-a9'), 'acc-tok-a9', 'acc-k-a9');
SELECT ok(
  pg_temp.ca34_code('a9') = 'customer_unavailable'
  AND (SELECT status = 'invalidated' AND invalidated_reason = 'customer_unavailable'
       FROM public.coach_athlete_invitations WHERE id = pg_temp.inv_id('acc-c1-a9'))
  AND NOT EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8103-0000000000a9'),
  '[AC-CUST-01,D-03] Customer archived after invitation invalidates as customer_unavailable');

-- PD-UX-07 existing Active relationship (INV-023, ID-022) ------------------------------------
SELECT pg_temp.ca34_snap('aa');
SELECT pg_temp.ca34_accept('aa', '00000000-0000-4000-8103-0000000000aa', pg_temp.inv_id('acc-c2-aa'), 'acc-tok-aa-c2', 'acc-k-aa');
SELECT is(pg_temp.ca34_code('aa'), 'active_relationship_exists', '[INV-023,ID-022] Athlete with an Active relationship cannot accept');
SELECT ok(
  pg_temp.ca34_delta('aa')
    = pg_temp.ca34_expect('{"invitations_pending":-2,"outbox_with_secret":-2,"audit_events":1,"idempotency":1}')
  AND (SELECT bool_and(status = 'invalidated' AND invalidated_reason = 'active_relationship_exists')
       FROM public.coach_athlete_invitations WHERE customer_id IN ('acc-c2-aa', 'acc-c3-aa'))
  AND (SELECT count(*) = 1 AND bool_and(r.status = 'active' AND r.coach_user_id = '00000000-0000-4000-8103-0000000000c1')
       FROM public.coach_athlete_relationships r JOIN public.athlete_profiles ap ON ap.id = r.athlete_profile_id
       WHERE ap.user_id = '00000000-0000-4000-8103-0000000000aa'),
  '[INV-023,ID-022,AC-INV-07] existing relationship preserved; same-email group Invalidated; no new profile/mapping/relationship');
SELECT ok(
  EXISTS (SELECT 1 FROM public.coach_athlete_audit_events a
          WHERE a.resource_id = pg_temp.inv_id('acc-c2-aa') AND a.outcome = 'active_relationship_exists'
            AND a.event_type = 'invitation_invalidated' AND a.metadata = '{}'::jsonb),
  '[D-3,Contract 5.4 step 9] active_relationship_exists commits one minimal audit event');

-- Self invitation, mapping conflicts and reactivation ----------------------------------------
SELECT pg_temp.ca34_snap('self');
SELECT pg_temp.ca34_accept('self', '00000000-0000-4000-8103-0000000000c1', pg_temp.inv_id('acc-c1-self'), 'acc-tok-self', 'acc-k-self');
SELECT ok(
  pg_temp.ca34_code('self') = 'self_invite_not_allowed'
  AND pg_temp.ca34_delta('self') = pg_temp.ca34_expect('{"idempotency":1}'),
  '[INV-011] self-invitation is rejected without profile, mapping or relationship');
SELECT pg_temp.ca34_snap('ab');
SELECT pg_temp.ca34_accept('ab', '00000000-0000-4000-8103-0000000000ab', pg_temp.inv_id('acc-c1-ab'), 'acc-tok-ab', 'acc-k-ab');
SELECT ok(
  pg_temp.ca34_code('ab') = 'accepted'
  AND (pg_temp.ca34_delta('ab') ->> 'mappings')::int = 0
  AND (pg_temp.ca34_delta('ab') ->> 'mappings_active')::int = 1
  AND (SELECT archived_at IS NULL AND archived_by IS NULL FROM public.coach_customer_athlete_mappings WHERE customer_id = 'acc-c1-ab')
  AND (SELECT mapping_id FROM public.coach_athlete_relationships WHERE id = (pg_temp.ca34_r('ab') ->> 'relationship_id')::uuid)
      = (SELECT id FROM public.coach_customer_athlete_mappings WHERE customer_id = 'acc-c1-ab'),
  '[ID-019,AC-MAP-03] exact archived mapping is reactivated in place and reused by the new relationship');
SELECT pg_temp.ca34_snap('ac');
SELECT pg_temp.ca34_accept('ac', '00000000-0000-4000-8103-0000000000ac', pg_temp.inv_id('acc-c1-ac'), 'acc-tok-ac', 'acc-k-ac');
SELECT ok(
  pg_temp.ca34_code('ac') = 'mapping_conflict'
  AND pg_temp.ca34_delta('ac') = pg_temp.ca34_expect('{"idempotency":1}')
  AND (SELECT status FROM public.coach_athlete_invitations WHERE id = pg_temp.inv_id('acc-c1-ac')) = 'pending'
  AND NOT EXISTS (SELECT 1 FROM public.athlete_profiles WHERE user_id = '00000000-0000-4000-8103-0000000000ac'),
  '[ID-020,AC-MAP-01] Customer mapped to another Athlete fails closed with no partial writes');
SELECT pg_temp.ca34_snap('ae');
SELECT pg_temp.ca34_accept('ae', '00000000-0000-4000-8103-0000000000ae', pg_temp.inv_id('acc-c1-ae2'), 'acc-tok-ae', 'acc-k-ae');
SELECT ok(
  pg_temp.ca34_code('ae') = 'active_mapping_exists'
  AND pg_temp.ca34_delta('ae') = pg_temp.ca34_expect('{"idempotency":1}'),
  '[ID-021,AC-MAP-02] a second non-archived mapping for the same Coach/Athlete is refused without writes');
SELECT pg_temp.ca34_accept('af', '00000000-0000-4000-8103-0000000000af', pg_temp.inv_id('acc-c1-af'), 'acc-tok-af', 'acc-k-af');
SELECT is(pg_temp.ca34_code('af'), 'accepted',
  '[AC-INV-04,INV-014] current Auth email is compared with lower(btrim()) on both sides');

SELECT * FROM finish();
ROLLBACK;
