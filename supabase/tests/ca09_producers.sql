-- CA09-PRODUCER: transactional in-app events for the invitation lifecycle, verified
-- Auth association, absence of account enumeration and the expiry sweep.
-- Synthetic fixtures only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
\ir helpers/ca09_fixtures.psql
SELECT plan(31);

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8201-0000000000c1';
  v_customer text;
  p uuid;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca09.prd.coach1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a1', 'ca09.prd.verified@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a2', 'ca09.prd.unverified@example.test', false);
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a3', 'ca09.prd.twice@example.test');
  -- GoTrue's unique email index excludes SSO users, so two verified rows are possible.
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a4', 'ca09.prd.twice-sso@example.test');
  UPDATE auth.users SET is_sso_user = true WHERE id = '00000000-0000-4000-8201-0000000000a4';
  UPDATE auth.users SET email = 'ca09.prd.twice@example.test' WHERE id = '00000000-0000-4000-8201-0000000000a4';
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a5', 'ca09.prd.deleted@example.test');
  UPDATE auth.users SET deleted_at = now() WHERE id = '00000000-0000-4000-8201-0000000000a5';
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a6', 'ca09.prd.actor@example.test');
  -- An AthleteProfile whose user has another address must never attract an event.
  p := pg_temp.ca34_profile(pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a7', 'ca09.prd.profile@example.test'));
  PERFORM pg_temp.ca34_profile('00000000-0000-4000-8201-0000000000a6');
  FOREACH v_customer IN ARRAY ARRAY['verified','unknown','unverified','twice','deleted','case','profile','accept',
      'reject','revoke-u','invalid','replace','x-resend','x-revoke','x-reject','x-block','x-accept','late',
      'f-create','f-reject','f-revoke','f-sweep','f-audit','sweep-live'] LOOP
    PERFORM pg_temp.ca34_customer(c1, 'prd-' || v_customer);
  END LOOP;
END
$fixtures$;

CREATE FUNCTION pg_temp.mk(p_key text, p_customer text, p_email text) RETURNS jsonb LANGUAGE sql AS $$
  SELECT pg_temp.ca34_create(p_key, '00000000-0000-4000-8201-0000000000c1', 'prd-' || p_customer, p_email, 'prd-k-' || p_key)
$$;
CREATE FUNCTION pg_temp.inv(p_key text) RETURNS uuid LANGUAGE sql AS $$
  SELECT (pg_temp.ca34_r(p_key) ->> 'invitation_id')::uuid
$$;

-- Created: verified association --------------------------------------------------------
SELECT pg_temp.mk('verified', 'verified', 'ca09.prd.verified@example.test');
SELECT is(pg_temp.ca09_event_count(pg_temp.inv('verified'), 'created', 'pending'), 1::bigint,
  '[CA09-T03,NOT-001] creation stores exactly one in-app event for a verified existing account');
SELECT ok(
  (SELECT e ->> 'recipient_user_id' = '00000000-0000-4000-8201-0000000000a1'
      AND e -> 'payload' = jsonb_build_object('invitation_id', pg_temp.inv('verified'))
      AND e ->> 'resource_type' = 'invitation' AND e ->> 'secret_payload_ciphertext' IS NULL
      AND e ->> 'attempt_count' = '0' AND e ->> 'next_attempt_at' IS NULL
   FROM jsonb_array_elements(pg_temp.ca09_events(pg_temp.inv('verified'))) e),
  '[CA09-T04,CA09-T05] the event binds the verified Auth user and carries only the invitation id');
SELECT is(
  (SELECT count(*) FROM public.notification_outbox WHERE resource_id = pg_temp.inv('verified')
     AND channel = 'email' AND template_key = 'coach_athlete_invitation' AND secret_payload_ciphertext IS NOT NULL),
  1::bigint, '[CA09-T03,NOT-001] the independent email intent is unchanged');
SELECT pg_temp.mk('case', 'case', '  CA09.PRD.Verified@Example.TEST ');
SELECT is(pg_temp.ca09_events(pg_temp.inv('case')) -> 0 ->> 'recipient_user_id', '00000000-0000-4000-8201-0000000000a1',
  '[CA09-T04] association uses the exact normalized address');

SELECT pg_temp.mk('unknown', 'unknown', 'ca09.prd.nobody@example.test');
SELECT pg_temp.mk('unverified', 'unverified', 'ca09.prd.unverified@example.test');
SELECT pg_temp.mk('twice', 'twice', 'ca09.prd.twice@example.test');
SELECT pg_temp.mk('deleted', 'deleted', 'ca09.prd.deleted@example.test');
SELECT is(pg_temp.ca09_events(pg_temp.inv('unknown')), '[]'::jsonb, '[CA09-T04] no account: no in-app event');
SELECT is(pg_temp.ca09_events(pg_temp.inv('unverified')), '[]'::jsonb, '[CA09-T04] unverified account: no in-app event');
SELECT is(pg_temp.ca09_events(pg_temp.inv('twice')), '[]'::jsonb, '[CA09-T04] two verified accounts for one address: no in-app event');
SELECT is(pg_temp.ca09_events(pg_temp.inv('deleted')), '[]'::jsonb, '[CA09-T04] soft-deleted account: no in-app event');
SELECT pg_temp.mk('profile', 'profile', 'ca09.prd.old-address@example.test');
SELECT ok(
  pg_temp.ca09_events(pg_temp.inv('profile')) = '[]'::jsonb
  AND NOT EXISTS (
    SELECT 1 FROM pg_proc WHERE proname IN ('coach_athlete_resolve_verified_auth_user',
      'emit_coach_athlete_invitation_in_app_event', 'coach_athlete_resolve_notification_recipient')
      AND prosrc ~* 'athlete_profiles'),
  '[CA09-T04] no AthleteProfile lookup exists on the association path');

-- No account enumeration through any Coach-visible result --------------------------------
SELECT is(
  (SELECT count(DISTINCT (pg_temp.ca34_r(k) - 'invitation_id' - 'expires_at', ARRAY(SELECT jsonb_object_keys(pg_temp.ca34_r(k)))))
   FROM unnest(ARRAY['verified', 'unknown', 'unverified', 'twice', 'deleted']) k),
  1::bigint, '[CA09-T04] create returns the same result whether or not an account exists');
SELECT is(
  (SELECT count(DISTINCT (a.event_type, a.outcome, a.metadata)) FROM public.coach_athlete_audit_events a
   WHERE a.resource_id IN (pg_temp.inv('verified'), pg_temp.inv('unknown'), pg_temp.inv('unverified'), pg_temp.inv('twice'))),
  1::bigint, '[CA09-T04] audit records do not reveal account existence');
SELECT pg_temp.ca34_coach_list('coach-list', '00000000-0000-4000-8201-0000000000c1');
SELECT ok(
  NOT EXISTS (SELECT 1 FROM jsonb_array_elements(pg_temp.ca34_r('coach-list')) e
              WHERE e ?| ARRAY['recipient_user_id', 'in_app', 'account_exists'])
  AND (SELECT count(DISTINCT ARRAY(SELECT jsonb_object_keys(e))) FROM jsonb_array_elements(pg_temp.ca34_r('coach-list')) e) = 1,
  '[CA09-T04] the Coach invitation list has no account-dependent field');

-- A later account is not notified retroactively ------------------------------------------------
SELECT pg_temp.mk('late', 'late', 'ca09.prd.late@example.test');
SELECT pg_temp.ca34_user('00000000-0000-4000-8201-0000000000a8', 'ca09.prd.late@example.test');
SELECT ok(
  pg_temp.ca09_events(pg_temp.inv('late')) = '[]'::jsonb
  AND jsonb_array_length(pg_temp.ca34_coach_list('late-list', '00000000-0000-4000-8201-0000000000c1')) > 0,
  '[CA09-T04,R-71] an account created after the invitation gets no retroactive event');

-- Replay ------------------------------------------------------------------------------------------
SELECT pg_temp.ca34_create('verified-replay', '00000000-0000-4000-8201-0000000000c1', 'prd-verified',
  'ca09.prd.verified@example.test', 'prd-k-verified');
SELECT pg_temp.ca34_resend('verified-resend', '00000000-0000-4000-8201-0000000000c1', pg_temp.inv('verified'), 'prd-k-resend');
SELECT ok(
  pg_temp.ca34_r('verified-replay') ->> 'replayed' = 'true' AND pg_temp.ca34_code('verified-resend') = 'delivery_queued'
  AND pg_temp.ca09_event_count(pg_temp.inv('verified'), 'created') = 1,
  '[OUTBOX-08,CA09-T06] idempotent replay and resend create no second in-app event');

-- Revoked ----------------------------------------------------------------------------------------
SELECT pg_temp.ca34_revoke('revoke', '00000000-0000-4000-8201-0000000000c1', pg_temp.inv('verified'), 'prd-k-revoke');
SELECT ok(
  pg_temp.ca09_event_count(pg_temp.inv('verified'), 'revoked', 'pending') = 1
  AND pg_temp.ca09_event_count(pg_temp.inv('verified'), 'created', 'cancelled') = 1
  AND (SELECT bool_and(e ->> 'recipient_user_id' = '00000000-0000-4000-8201-0000000000a1')
       FROM jsonb_array_elements(pg_temp.ca09_events(pg_temp.inv('verified'))) e),
  '[CA09-T03] revocation notifies the verified athlete once and cancels the undelivered created event');
SELECT pg_temp.ca34_revoke('revoke-replay', '00000000-0000-4000-8201-0000000000c1', pg_temp.inv('verified'), 'prd-k-revoke');
SELECT pg_temp.ca34_revoke('revoke-u', '00000000-0000-4000-8201-0000000000c1', pg_temp.inv('unverified'), 'prd-k-revoke-u');
SELECT ok(
  pg_temp.ca09_event_count(pg_temp.inv('verified'), 'revoked') = 1
  AND pg_temp.ca34_code('revoke-u') = 'revoked' AND pg_temp.ca09_events(pg_temp.inv('unverified')) = '[]'::jsonb
  AND (pg_temp.ca34_r('revoke') - 'invitation_id') = (pg_temp.ca34_r('revoke-u') - 'invitation_id'),
  '[CA09-T04] revoke replay adds nothing; without a verified account there is no event and the same Coach result');

-- Rejected ---------------------------------------------------------------------------------------
SELECT pg_temp.mk('reject', 'reject', 'ca09.prd.actor@example.test');
SELECT pg_temp.ca34_reject('rejected', '00000000-0000-4000-8201-0000000000a6', pg_temp.inv('reject'), 'prd-k-rejected');
SELECT ok(
  pg_temp.ca34_code('rejected') = 'rejected'
  AND pg_temp.ca09_event_count(pg_temp.inv('reject'), 'rejected', 'pending') = 1
  AND NOT EXISTS (SELECT 1 FROM public.notification_outbox WHERE resource_id = pg_temp.inv('reject')
                  AND channel = 'email' AND template_key <> 'coach_athlete_invitation'),
  '[CA09-T03] rejection stores one Coach in-app event and no email-channel rejection intent');

-- Accepted ---------------------------------------------------------------------------------------
SELECT pg_temp.mk('accept', 'accept', 'ca09.prd.actor@example.test');
SELECT pg_temp.mk('invalid', 'invalid', 'ca09.prd.actor@example.test');
SELECT pg_temp.ca34_accept('accepted', '00000000-0000-4000-8201-0000000000a6', pg_temp.inv('accept'),
  pg_temp.ca34_outbox_token(pg_temp.inv('accept')), 'prd-k-accepted');
SELECT ok(
  pg_temp.ca34_code('accepted') = 'accepted'
  AND pg_temp.ca09_event_count((pg_temp.ca34_r('accepted') ->> 'relationship_id')::uuid, 'accepted', 'pending') = 1
  AND jsonb_array_length(pg_temp.ca09_events(pg_temp.inv('accept'))) = 1
  AND pg_temp.ca09_event_count(pg_temp.inv('accept'), 'created', 'cancelled') = 1,
  '[CA09-T03,OUTBOX-01] acceptance stores one relationship event and cancels the undelivered created event');
SELECT ok(
  pg_temp.ca34_inv(pg_temp.inv('invalid')) ->> 'status' = 'invalidated'
  AND jsonb_array_length(pg_temp.ca09_events(pg_temp.inv('invalid'))) = 1
  AND pg_temp.ca09_event_count(pg_temp.inv('invalid'), 'created', 'cancelled') = 1,
  '[CA09-T03,CA09-T11] invalidation is outside the notified lifecycle: only the created event is cancelled');
SELECT pg_temp.ca34_snap('rel-revoke');
UPDATE public.coach_athlete_relationships SET status = 'revoked', revoked_at = now(), revoked_by = coach_user_id
WHERE id = (pg_temp.ca34_r('accepted') ->> 'relationship_id')::uuid;
SELECT is(pg_temp.ca34_delta('rel-revoke') -> 'outbox', '0'::jsonb,
  '[CA09-T03] relationship revocation produces no invitation event');

-- Expired: every command that materializes expiry ----------------------------------------------------
CREATE FUNCTION pg_temp.expired_invite(p_key text, p_email text DEFAULT 'ca09.prd.actor@example.test') RETURNS uuid LANGUAGE sql AS $$
  SELECT pg_temp.ca09_set(p_key, pg_temp.ca34_invite('00000000-0000-4000-8201-0000000000c1', 'prd-' || p_key, p_email,
                                                     'prd-tok-' || p_key, interval '8 days'))
$$;
SELECT pg_temp.expired_invite(k) FROM unnest(ARRAY['replace','x-resend','x-revoke','x-reject','x-block','x-accept']) k;
SELECT pg_temp.mk('replace-new', 'replace', 'ca09.prd.nobody@example.test');
SELECT pg_temp.ca34_resend('x-resend', '00000000-0000-4000-8201-0000000000c1', pg_temp.ca09_id('x-resend'), 'prd-k-x1');
SELECT pg_temp.ca34_revoke('x-revoke', '00000000-0000-4000-8201-0000000000c1', pg_temp.ca09_id('x-revoke'), 'prd-k-x2');
SELECT pg_temp.ca34_reject('x-reject', '00000000-0000-4000-8201-0000000000a6', pg_temp.ca09_id('x-reject'), 'prd-k-x3');
SELECT pg_temp.ca34_block('x-block', '00000000-0000-4000-8201-0000000000a6', pg_temp.ca09_id('x-block'), 'prd-k-x4');
SELECT pg_temp.ca34_accept('x-accept', '00000000-0000-4000-8201-0000000000a6', pg_temp.ca09_id('x-accept'), 'prd-tok-x-accept', 'prd-k-x5');
SELECT ok(
  pg_temp.ca34_code('replace-new') = 'created' AND pg_temp.ca34_code('x-resend') = 'invitation_expired'
  AND pg_temp.ca34_code('x-revoke') = 'invitation_expired' AND pg_temp.ca34_code('x-reject') = 'invitation_expired'
  AND pg_temp.ca34_code('x-block') = 'block_unavailable' AND pg_temp.ca34_code('x-accept') = 'invitation_expired',
  '[CA09-T14] the six expiry-materializing commands keep their approved results');
SELECT is(
  (SELECT string_agg(k || '=' || (pg_temp.ca34_inv(pg_temp.ca09_id(k)) ->> 'status') || ':'
                     || pg_temp.ca09_event_count(pg_temp.ca09_id(k), 'expired', 'pending') || ':'
                     || pg_temp.ca09_event_count(pg_temp.ca09_id(k), 'revoked') || ':'
                     || pg_temp.ca09_event_count(pg_temp.ca09_id(k), 'rejected'), ',' ORDER BY k)
   FROM unnest(ARRAY['replace','x-resend','x-revoke','x-reject','x-block','x-accept']) k),
  'replace=expired:1:0:0,x-accept=expired:1:0:0,x-block=expired:1:0:0,x-reject=expired:1:0:0,x-resend=expired:1:0:0,x-revoke=expired:1:0:0',
  '[CA09-T03,CA09-T14] each path emits exactly one expired event and no revoked or rejected event');

-- Expiry sweep ---------------------------------------------------------------------------------------
SELECT pg_temp.ca09_set('live', pg_temp.ca34_invite('00000000-0000-4000-8201-0000000000c1', 'prd-sweep-live',
  'ca09.prd.nobody@example.test', 'prd-tok-live'));
DO $many$
BEGIN
  FOR i IN 1..27 LOOP
    PERFORM pg_temp.ca34_customer('00000000-0000-4000-8201-0000000000c1', 'prd-s' || i);
    PERFORM pg_temp.expired_invite('s' || i, 'ca09.prd.s' || i || '@example.test');
  END LOOP;
END
$many$;
SELECT is(pg_temp.ca09_sweep(), '{"expired": 25}'::jsonb, '[CA09-T14] one sweep transitions at most the approved batch of 25');
SELECT is(pg_temp.ca09_sweep(), '{"expired": 2}'::jsonb, '[CA09-T14] the next sweep continues with the remainder');
SELECT is(pg_temp.ca09_sweep(), '{"expired": 0}'::jsonb, '[CA09-T14] a repeated sweep is a no-op');
SELECT ok(
  (SELECT bool_and(pg_temp.ca34_inv(pg_temp.ca09_id('s' || i)) ->> 'status' = 'expired'
                   AND pg_temp.ca09_event_count(pg_temp.ca09_id('s' || i), 'expired') = 1
                   AND pg_temp.ca34_secret_count(pg_temp.ca09_id('s' || i)) = 0) FROM generate_series(1, 27) i)
  AND pg_temp.ca34_inv(pg_temp.ca09_id('live')) ->> 'status' = 'pending'
  AND pg_temp.ca34_secret_count(pg_temp.ca09_id('live')) = 1,
  '[CA09-T14] swept invitations have one event and no delivery secret; an unexpired invitation is untouched');
SELECT is(
  (SELECT count(*) FROM public.coach_athlete_audit_events a WHERE a.event_type = 'invitation_expired'
     AND a.actor_user_id IS NULL AND a.metadata = '{"source": "expiry_sweep"}'::jsonb
     AND a.resource_id IN (SELECT pg_temp.ca09_id('s' || i) FROM generate_series(1, 27) i)),
  27::bigint, '[CA09-T14] each swept transition has one actor-less audit event');

-- Rollback --------------------------------------------------------------------------------------------
SELECT pg_temp.ca09_set('f-reject', pg_temp.ca34_invite('00000000-0000-4000-8201-0000000000c1', 'prd-f-reject', 'ca09.prd.actor@example.test', 'prd-tok-f1'));
SELECT pg_temp.ca09_set('f-revoke', pg_temp.ca34_invite('00000000-0000-4000-8201-0000000000c1', 'prd-f-revoke', 'ca09.prd.actor@example.test', 'prd-tok-f2'));
SELECT pg_temp.expired_invite('f-sweep');
SELECT pg_temp.ca34_snap('fault');
SELECT pg_temp.ca09_arm('notification_outbox', 'INSERT');
SELECT pg_temp.mk('f-create', 'f-create', 'ca09.prd.actor@example.test');
SELECT pg_temp.ca34_reject('f-reject', '00000000-0000-4000-8201-0000000000a6', pg_temp.ca09_id('f-reject'), 'prd-k-f1');
SELECT pg_temp.ca34_revoke('f-revoke', '00000000-0000-4000-8201-0000000000c1', pg_temp.ca09_id('f-revoke'), 'prd-k-f2');
INSERT INTO ca34_results VALUES ('f-sweep', pg_temp.ca09_sweep());
SELECT pg_temp.ca09_disarm('notification_outbox');
SELECT ok(
  (SELECT bool_and(pg_temp.ca09_faulted(pg_temp.ca34_r(k))) FROM unnest(ARRAY['f-create', 'f-reject', 'f-revoke', 'f-sweep']) k),
  '[CA09-T15] the injected event-insert fault reaches create, reject, revoke and sweep');
SELECT ok(
  pg_temp.ca34_delta('fault') = pg_temp.ca34_expect()
  AND (SELECT bool_and(pg_temp.ca34_inv(pg_temp.ca09_id(k)) ->> 'status' = 'pending') FROM unnest(ARRAY['f-reject', 'f-revoke', 'f-sweep']) k),
  '[CA09-T15,NOT-006] when the event cannot be stored the business transition does not happen');
SELECT pg_temp.ca09_arm('coach_athlete_audit_events', 'INSERT');
SELECT pg_temp.mk('f-create2', 'f-audit', 'ca09.prd.actor@example.test');
SELECT pg_temp.ca34_revoke('f-revoke2', '00000000-0000-4000-8201-0000000000c1', pg_temp.ca09_id('f-revoke'), 'prd-k-f3');
INSERT INTO ca34_results VALUES ('f-sweep2', pg_temp.ca09_sweep());
SELECT pg_temp.ca09_disarm('coach_athlete_audit_events');
SELECT ok(
  (SELECT bool_and(pg_temp.ca09_faulted(pg_temp.ca34_r(k))) FROM unnest(ARRAY['f-create2', 'f-revoke2', 'f-sweep2']) k)
  AND pg_temp.ca34_delta('fault') = pg_temp.ca34_expect()
  AND pg_temp.ca09_event_count(pg_temp.ca09_id('f-revoke'), 'revoked') = 0
  AND pg_temp.ca09_event_count(pg_temp.ca09_id('f-sweep'), 'expired') = 0
  AND pg_temp.ca09_event_count(pg_temp.ca09_id('f-revoke'), 'created', 'pending') = 1,
  '[CA09-T15,NOT-006] when the business operation rolls back no event or cancellation remains');
SELECT is(pg_temp.ca09_sweep(), '{"expired": 1}'::jsonb, '[CA09-T14,CA09-T15] the rolled-back expiry completes on the next sweep');

SELECT * FROM finish();
ROLLBACK;
