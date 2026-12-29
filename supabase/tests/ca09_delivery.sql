-- CA09-DELIVERY: claim, validation, recipient resolution, atomic inbox + acknowledge,
-- fencing, retry policy, terminal failure and cancellation. Worker RPCs run as
-- service_role. Synthetic fixtures only; the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
\ir helpers/ca09_fixtures.psql
SELECT plan(41);

-- Executor access to the worker-owned pure functions, for exact boundary assertions only.
GRANT coach_athlete_worker TO postgres WITH INHERIT TRUE, SET TRUE;

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8202-0000000000c1';
  v text;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca09.dlv.coach1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8202-0000000000a1', 'ca09.dlv.a1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8202-0000000000a2', 'ca09.dlv.a2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8202-0000000000a3', 'ca09.dlv.a3@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8202-0000000000a4', 'ca09.dlv.a4@example.test');
  FOREACH v IN ARRAY ARRAY['created','revoked','accepted','rejected','expired','bad','lease','retry','loop',
                           'cancel','cancel2','atomic','moved','unver','stale','rel2','null'] LOOP
    PERFORM pg_temp.ca34_customer(c1, 'dlv-' || v);
  END LOOP;
END
$fixtures$;

CREATE FUNCTION pg_temp.inv(p_key text, p_user text DEFAULT 'a1', p_age interval DEFAULT interval '0') RETURNS uuid LANGUAGE sql AS $$
  SELECT pg_temp.ca09_set(p_key, pg_temp.ca34_invite('00000000-0000-4000-8202-0000000000c1', 'dlv-' || p_key,
    'ca09.dlv.' || p_user || '@example.test', 'dlv-tok-' || p_key, p_age))
$$;
CREATE FUNCTION pg_temp.event_of(p_key text, p_template text) RETURNS uuid LANGUAGE sql AS $$
  SELECT id FROM public.notification_outbox
  WHERE resource_id = pg_temp.ca09_id(p_key) AND template_key = 'coach_athlete_invitation_' || p_template
$$;
CREATE FUNCTION pg_temp.token(p jsonb) RETURNS uuid LANGUAGE sql AS $$ SELECT (p ->> 'lease_token')::uuid $$;
-- Claims and delivers one row; returns the delivery result.
CREATE FUNCTION pg_temp.go(p_id uuid) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb := pg_temp.ca09_claim_one(p_id);
BEGIN
  RETURN pg_temp.ca09_deliver(p_id, pg_temp.token(v));
END
$$;
-- Row state without the volatile timestamps.
CREATE FUNCTION pg_temp.st(p_id uuid) RETURNS text LANGUAGE sql AS $$
  SELECT concat_ws(':', status, attempt_count, COALESCE(last_error_code, '-'),
    CASE WHEN lease_token IS NULL THEN 'nolease' ELSE 'lease' END) FROM public.notification_outbox WHERE id = p_id
$$;

-- Five lifecycle events end to end ------------------------------------------------------------------
SELECT pg_temp.inv('created'), pg_temp.inv('revoked'), pg_temp.inv('rejected'), pg_temp.inv('accepted', 'a2');
SELECT pg_temp.inv('expired', 'a1', interval '8 days');
SELECT is(pg_temp.ca09_run(), (SELECT jsonb_agg('{"outcome": "delivered"}'::jsonb) FROM generate_series(1, 5)),
  '[CA09-T03,OUTBOX-02] first pass delivers four created events and the swept expired event');
SELECT pg_temp.ca34_accept('accepted', '00000000-0000-4000-8202-0000000000a2', pg_temp.ca09_id('accepted'), 'dlv-tok-accepted', 'dlv-k-1');
SELECT pg_temp.ca09_set('rel', (pg_temp.ca34_r('accepted') ->> 'relationship_id')::uuid);
SELECT pg_temp.ca34_revoke('revoked', '00000000-0000-4000-8202-0000000000c1', pg_temp.ca09_id('revoked'), 'dlv-k-2');
SELECT pg_temp.ca34_reject('rejected', '00000000-0000-4000-8202-0000000000a1', pg_temp.ca09_id('rejected'), 'dlv-k-3');
SELECT is(pg_temp.ca09_run(), (SELECT jsonb_agg('{"outcome": "delivered"}'::jsonb) FROM generate_series(1, 3)),
  '[CA09-T03,OUTBOX-02] second pass delivers accepted, revoked and rejected');
SELECT is(
  (SELECT array_agg(i.k || '/' || replace(n.template_key, 'coach_athlete_invitation_', '') || '>' || right(n.recipient_user_id::text, 2)
                    || '/' || n.resource_type || '/v' || n.template_version ORDER BY i.k, n.template_key)
   FROM public.in_app_notifications n JOIN ca09_ids i ON i.id = n.resource_id),
  ARRAY['accepted/created>a2/invitation/v1', 'created/created>a1/invitation/v1', 'expired/expired>c1/invitation/v1',
        'rejected/created>a1/invitation/v1', 'rejected/rejected>c1/invitation/v1', 'rel/accepted>c1/relationship/v1',
        'revoked/created>a1/invitation/v1', 'revoked/revoked>a1/invitation/v1'],
  '[CA09-T03,OUTBOX-05] every event reaches exactly the contracted recipient');
SELECT ok(
  (SELECT bool_and(o.status = 'sent' AND o.sent_at IS NOT NULL AND o.attempt_count = 1 AND o.lease_token IS NULL)
   FROM public.notification_outbox o JOIN public.in_app_notifications n ON n.event_id = o.event_id),
  '[CA09-T06] each delivered event is acknowledged as sent');
SELECT ok(
  (SELECT bool_and(n.presentation = jsonb_build_object('category', 'coach_athlete_invitation',
                     'action', replace(n.template_key, 'coach_athlete_invitation_', ''))) FROM public.in_app_notifications n
   JOIN ca09_ids i ON i.id = n.resource_id),
  '[CA09-T05,OUTBOX-03,OUTBOX-06] presentation is the constant of the versioned template');
SELECT ok(
  (SELECT bool_and(to_jsonb(n)::text !~ '@|dlv-|token|cipher|customer|email')
   FROM public.in_app_notifications n JOIN ca09_ids i ON i.id = n.resource_id),
  '[CA09-T05,OUTBOX-06] inbox rows contain no email, token, ciphertext or Customer identifier');

-- Claim contract ---------------------------------------------------------------------------------------
SELECT pg_temp.inv('null');
SELECT is(pg_temp.ca09_row(pg_temp.event_of('null', 'created')) -> 'next_attempt_at', 'null'::jsonb,
  '[CA09-T07] a new event has no next attempt time');
SELECT pg_temp.ca34_snap('claim');
INSERT INTO ca34_results VALUES ('claim', pg_temp.ca09_claim());
SELECT is(jsonb_array_length(pg_temp.ca34_r('claim') -> 'events'), 1, '[CA09-T07] a new event with a NULL next attempt is due immediately');
SELECT is(
  (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(pg_temp.ca34_r('claim') -> 'events' -> 0) k),
  ARRAY['attempt_count','channel','event_id','lease_expires_at','lease_token','outbox_id','payload','resource_id','resource_type','template_key'],
  '[CA09-T05] the claim exposes no recipient, email or ciphertext');
SELECT ok(
  (SELECT (r ->> 'lease_expires_at')::timestamptz BETWEEN clock_timestamp() + interval '50 seconds' AND clock_timestamp() + interval '60 seconds'
          AND (r ->> 'attempt_count')::int = 1
   FROM (SELECT pg_temp.ca34_r('claim') -> 'events' -> 0 AS r) s)
  AND pg_temp.ca09_claim() -> 'events' = '[]'::jsonb,
  '[CA09-T07,CA09-T10] the lease is fixed at 60 seconds, the claim counts as attempt 1 and a live lease is not claimable');
SELECT ok(
  EXISTS (SELECT 1 FROM public.notification_outbox WHERE channel = 'email' AND status = 'pending')
  AND NOT EXISTS (SELECT 1 FROM public.notification_outbox WHERE channel = 'email' AND (status IN ('claimed', 'sent', 'failed') OR attempt_count > 0)),
  '[CA09-T01] due email-channel intents are left to CA-26');
DO $batch$
BEGIN
  FOR i IN 1..30 LOOP
    PERFORM pg_temp.ca09_event('coach_athlete_invitation_created', 'invitation', gen_random_uuid(), '{}');
  END LOOP;
END
$batch$;
INSERT INTO ca34_results VALUES ('batch', pg_temp.ca09_claim('ca09-w', 1000));
SELECT is(jsonb_array_length(pg_temp.ca34_r('batch') -> 'events'), 25, '[CA09-T10] a caller cannot exceed the approved batch of 25');
SELECT is((SELECT count(DISTINCT e ->> 'lease_token') FROM jsonb_array_elements(pg_temp.ca34_r('batch') -> 'events') e), 25::bigint,
  '[CA09-T07] every claimed row has its own lease token');
SELECT is(
  (SELECT array_agg(pg_temp.ca09_worker(q) ->> 'sqlstate') FROM unnest(ARRAY[
     'SELECT public.claim_notification_outbox(NULL)', 'SELECT public.claim_notification_outbox(''bad id'')',
     'SELECT public.claim_notification_outbox(''w'', 0)']) q),
  ARRAY['22023', '22023', '22023'], '[CA09-T07] invalid claim input is refused');
DELETE FROM public.notification_outbox WHERE channel <> 'email';

-- Unsupported and malformed events -----------------------------------------------------------------------
SELECT pg_temp.inv('bad');
DELETE FROM public.notification_outbox WHERE channel <> 'email';
CREATE TEMP TABLE bad_events (n int, expected text, id uuid) ON COMMIT DROP;
INSERT INTO bad_events
SELECT n, expected, pg_temp.ca09_event(template, rtype, rid, payload, '00000000-0000-4000-8202-0000000000a1', channel)
FROM (SELECT pg_temp.ca09_id('bad') AS b) x, LATERAL (VALUES
  (1, 'unsupported_channel', 'coach_athlete_invitation_created', 'invitation', b, jsonb_build_object('invitation_id', b), 'push'),
  (2, 'unsupported_template', 'execution_completed', 'invitation', b, jsonb_build_object('invitation_id', b), 'in_app'),
  (3, 'unsupported_template', 'coach_athlete_invitation', 'invitation', b, jsonb_build_object('invitation_id', b), 'in_app'),
  (4, 'unsupported_resource_type', 'coach_athlete_invitation_created', 'relationship', b, jsonb_build_object('invitation_id', b), 'in_app'),
  (5, 'unsupported_resource_type', 'coach_athlete_invitation_accepted', 'invitation', b, jsonb_build_object('relationship_id', b), 'in_app'),
  (6, 'invalid_payload', 'coach_athlete_invitation_created', 'invitation', b, '{}'::jsonb, 'in_app'),
  (7, 'invalid_payload', 'coach_athlete_invitation_created', 'invitation', b, jsonb_build_object('invitation_id', gen_random_uuid()), 'in_app'),
  (8, 'invalid_payload', 'coach_athlete_invitation_created', 'invitation', b, jsonb_build_object('invitation_id', b, 'recipient_user_id', b), 'in_app'),
  (9, 'invalid_payload', 'coach_athlete_invitation_created', 'invitation', b, '{"invitation_id": 1}'::jsonb, 'in_app'),
  (10, 'invalid_payload', 'coach_athlete_invitation_created', 'invitation', b, '{"invitation_id": null}'::jsonb, 'in_app'),
  (11, 'invalid_payload', 'coach_athlete_invitation_created', 'invitation', b, jsonb_build_object('relationship_id', b), 'in_app'),
  (12, 'resource_not_found', 'coach_athlete_invitation_created', 'invitation', '00000000-0000-4000-8202-00000000dead'::uuid,
       '{"invitation_id": "00000000-0000-4000-8202-00000000dead"}'::jsonb, 'in_app'),
  (13, 'resource_not_found', 'coach_athlete_invitation_accepted', 'relationship', '00000000-0000-4000-8202-00000000dead'::uuid,
       '{"relationship_id": "00000000-0000-4000-8202-00000000dead"}'::jsonb, 'in_app'),
  (14, 'resource_state_mismatch', 'coach_athlete_invitation_expired', 'invitation', b, jsonb_build_object('invitation_id', b), 'in_app')
) AS v(n, expected, template, rtype, rid, payload, channel);
SELECT is(
  (SELECT array_agg(n || ':' || (pg_temp.go(id) ->> 'error_code') ORDER BY n) FROM bad_events),
  (SELECT array_agg(n || ':' || expected ORDER BY n) FROM bad_events),
  '[CA09-T01,CA09-T02,OUTBOX-03,OUTBOX-04] each unsupported or malformed event is classified by the database');
SELECT ok(
  (SELECT bool_and(pg_temp.st(id) = 'failed:1:' || expected || ':nolease' AND pg_temp.ca09_inbox_count(id) = 0
                   AND (pg_temp.ca09_row(id) ->> 'failed_at') IS NOT NULL) FROM bad_events),
  '[CA09-T02,CA09-T10] permanent errors are terminal after one attempt and create no inbox row');
SELECT is(pg_temp.ca09_claim() -> 'events', '[]'::jsonb, '[CA09-T10] failed events are never claimed again');

-- Recipient resolution uses current authoritative state ----------------------------------------------------
SELECT pg_temp.inv('moved', 'a3'), pg_temp.inv('unver', 'a4'), pg_temp.inv('stale', 'a1');
UPDATE auth.users SET email = 'ca09.dlv.a3-new@example.test' WHERE id = '00000000-0000-4000-8202-0000000000a3';
UPDATE auth.users SET email = 'ca09.dlv.a3@example.test' WHERE id = '00000000-0000-4000-8202-0000000000a2';
UPDATE auth.users SET email_confirmed_at = NULL WHERE id = '00000000-0000-4000-8202-0000000000a4';
SELECT ok(
  pg_temp.go(pg_temp.event_of('moved', 'created')) = '{"outcome": "failed", "error_code": "recipient_unresolved"}'::jsonb
  AND NOT EXISTS (SELECT 1 FROM public.in_app_notifications WHERE resource_id = pg_temp.ca09_id('moved')),
  '[CA09-T04,OUTBOX-05] an event is not delivered to a different account that later owns the address');
SELECT is(pg_temp.go(pg_temp.event_of('unver', 'created')) ->> 'error_code', 'recipient_unresolved',
  '[CA09-T04] an account that is no longer verified receives nothing');
SELECT pg_temp.ca09_set('stale-event', pg_temp.ca09_event('coach_athlete_invitation_created', 'invitation', pg_temp.ca09_id('stale'),
  jsonb_build_object('invitation_id', pg_temp.ca09_id('stale')), NULL));
SELECT is(pg_temp.go(pg_temp.ca09_id('stale-event')) ->> 'error_code', 'recipient_unresolved',
  '[CA09-T04] an athlete event without a bound recipient is not guessed');
SELECT pg_temp.inv('rel2', 'a1');
SELECT pg_temp.ca34_accept('rel2', '00000000-0000-4000-8202-0000000000a1', pg_temp.ca09_id('rel2'), 'dlv-tok-rel2', 'dlv-k-4');
SELECT pg_temp.ca09_set('rel2', (pg_temp.ca34_r('rel2') ->> 'relationship_id')::uuid);
UPDATE public.coach_athlete_relationships SET status = 'revoked', revoked_at = now(), revoked_by = coach_user_id WHERE id = pg_temp.ca09_id('rel2');
SELECT ok(
  pg_temp.go(pg_temp.event_of('rel2', 'accepted')) ->> 'error_code' = 'resource_state_mismatch'
  AND NOT EXISTS (SELECT 1 FROM public.in_app_notifications WHERE resource_id = pg_temp.ca09_id('rel2')),
  '[CA09-T03,R-71] a former Coach receives no notification after relationship revocation');
DELETE FROM public.notification_outbox WHERE channel <> 'email';

-- Deduplication ----------------------------------------------------------------------------------------------
SELECT pg_temp.inv('lease', 'a1');
SELECT pg_temp.ca09_set('ev', pg_temp.event_of('lease', 'created'));
SELECT is(pg_temp.go(pg_temp.ca09_id('ev')), '{"outcome": "delivered"}'::jsonb, '[CA09-T06] first delivery is visible');
UPDATE public.notification_outbox SET status = 'pending', sent_at = NULL WHERE id = pg_temp.ca09_id('ev');
SELECT ok(
  pg_temp.go(pg_temp.ca09_id('ev')) = '{"outcome": "duplicate"}'::jsonb AND pg_temp.ca09_inbox_count(pg_temp.ca09_id('ev')) = 1
  AND pg_temp.st(pg_temp.ca09_id('ev')) = 'sent:2:-:nolease',
  '[CA09-T06,OUTBOX-07,NOT-007] a replayed event reuses the notification and is acknowledged');
SELECT throws_ok(
  $$INSERT INTO public.in_app_notifications (recipient_user_id, event_id, template_key, template_version, resource_type, resource_id)
    SELECT recipient_user_id, event_id, template_key, 1, resource_type, resource_id FROM public.in_app_notifications
    WHERE resource_id = pg_temp.ca09_id('lease')$$,
  '23505', NULL, '[CA09-T06] the database enforces one row per recipient and event');

-- Lease expiry and fencing --------------------------------------------------------------------------------------
UPDATE public.notification_outbox SET status = 'pending', sent_at = NULL, attempt_count = 0 WHERE id = pg_temp.ca09_id('ev');
DELETE FROM public.in_app_notifications WHERE resource_id = pg_temp.ca09_id('lease');
INSERT INTO ca34_results VALUES ('lease1', pg_temp.ca09_claim_one(pg_temp.ca09_id('ev'), 'worker-a'));
SELECT pg_temp.ca09_expire_lease(pg_temp.ca09_id('ev'));
SELECT ok(
  pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('lease1'))) = '{"outcome": "lease_lost"}'::jsonb
  AND pg_temp.ca09_inbox_count(pg_temp.ca09_id('ev')) = 0,
  '[CA09-T08,CA09-T09] an expired lease cannot deliver even before another claim');
INSERT INTO ca34_results VALUES ('lease2', pg_temp.ca09_claim_one(pg_temp.ca09_id('ev'), 'worker-b'));
SELECT ok(
  pg_temp.ca34_r('lease2') ->> 'outbox_id' = pg_temp.ca34_r('lease1') ->> 'outbox_id'
  AND pg_temp.ca34_r('lease2') ->> 'lease_token' <> pg_temp.ca34_r('lease1') ->> 'lease_token'
  AND pg_temp.ca34_r('lease2') ->> 'attempt_count' = '2',
  '[CA09-T08,OPS-001] an expired lease is reclaimed with a fresh token and counts as the next attempt');
SELECT ok(
  (SELECT bool_and(r = '{"outcome": "lease_lost"}'::jsonb) FROM (VALUES
     (pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('lease1')))),
     (pg_temp.ca09_retry(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('lease1')))),
     (pg_temp.ca09_fail(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('lease1')))),
     (pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), NULL)),
     (pg_temp.ca09_deliver('00000000-0000-4000-8202-00000000dead', pg_temp.token(pg_temp.ca34_r('lease2'))))) v(r))
  AND pg_temp.ca09_row(pg_temp.ca09_id('ev')) ->> 'lease_token' = pg_temp.ca34_r('lease2') ->> 'lease_token'
  AND pg_temp.ca09_row(pg_temp.ca09_id('ev')) ->> 'claimed_by' = 'worker-b' AND pg_temp.ca09_inbox_count(pg_temp.ca09_id('ev')) = 0,
  '[CA09-T09,OPS-005] a stale, missing or foreign token cannot deliver, retry or fail and changes nothing');
SELECT is(pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('lease2'))), '{"outcome": "delivered"}'::jsonb,
  '[CA09-T08] the current lease holder delivers');

-- Backoff boundaries ---------------------------------------------------------------------------------------------
SELECT is(
  (SELECT array_agg(extract(epoch FROM public.coach_athlete_notification_backoff(n, 0))::numeric::float8 || '..'
                    || extract(epoch FROM public.coach_athlete_notification_backoff(n, 1))::numeric::float8 ORDER BY n) FROM generate_series(1, 8) n),
  ARRAY['0..30', '0..60', '0..120', '0..240', '0..480', '0..900', '0..900', '0..900'],
  '[CA09-T10] exact full-jitter lower and upper bounds: zero to the computed delay, capped at 15 minutes');
SELECT ok(
  public.coach_athlete_notification_backoff(2147483647, 1) = interval '15 minutes'
  AND public.coach_athlete_notification_backoff(1, 0.5) = interval '15 seconds'
  AND (SELECT count(*) = 5 FROM unnest(ARRAY['0, 0.5', 'NULL, 0.5', '1, NULL', '1, -0.01', '1, 1.01']) a
       WHERE pg_temp.ca34_rpc(NULL, format('SELECT to_jsonb(public.coach_athlete_notification_backoff(%s)::text)', a), 'coach_athlete_worker') ->> 'sqlstate' = '22023'),
  '[CA09-T10] backoff is deterministic for its inputs, cannot overflow and refuses invalid input');
SELECT is((SELECT to_jsonb(p) FROM public.coach_athlete_notification_policy() p),
  '{"max_attempts": 5, "initial_backoff": "00:00:30", "max_backoff": "00:15:00", "lease_duration": "00:01:00", "batch_size": 25}'::jsonb,
  '[CA09-T10] the approved operational baseline is the stored policy');

-- Retry budget ------------------------------------------------------------------------------------------------------
SELECT pg_temp.inv('retry', 'a1');
SELECT pg_temp.ca09_set('ev', pg_temp.event_of('retry', 'created'));
CREATE TEMP TABLE retries (n int, outcome text, state text, seconds float8) ON COMMIT DROP;
DO $retries$
DECLARE
  v jsonb;
  r jsonb;
  t timestamptz;
BEGIN
  FOR n IN 1..5 LOOP
    UPDATE public.notification_outbox SET next_attempt_at = clock_timestamp() - interval '1 second'
    WHERE id = pg_temp.ca09_id('ev') AND next_attempt_at IS NOT NULL;
    v := pg_temp.ca09_claim_one(pg_temp.ca09_id('ev'));
    t := clock_timestamp();
    r := pg_temp.ca09_retry(pg_temp.ca09_id('ev'), pg_temp.token(v));
    INSERT INTO retries VALUES (n, r ->> 'outcome', pg_temp.st(pg_temp.ca09_id('ev')), extract(epoch FROM (r ->> 'next_attempt_at')::timestamptz - t));
  END LOOP;
END
$retries$;
SELECT is((SELECT array_agg(outcome || '=' || state ORDER BY n) FROM retries),
  ARRAY['retry_scheduled=pending:1:delivery_error:nolease', 'retry_scheduled=pending:2:delivery_error:nolease',
        'retry_scheduled=pending:3:delivery_error:nolease', 'retry_scheduled=pending:4:delivery_error:nolease',
        'failed=failed:5:delivery_error:nolease'],
  '[CA09-T10,OUTBOX-07] four retries are scheduled and the fifth failed attempt is terminal');
SELECT ok(
  (SELECT bool_and(seconds >= 0 AND seconds <= 30 * 2 ^ (n - 1) + 1) FROM retries WHERE n < 5)
  AND (SELECT seconds IS NULL FROM retries WHERE n = 5)
  AND pg_temp.ca09_inbox_count(pg_temp.ca09_id('ev')) = 0,
  '[CA09-T10] each stored next attempt lies inside full-jitter bounds (one second clock tolerance)');
SELECT pg_temp.inv('loop', 'a1');
SELECT pg_temp.ca09_set('ev', pg_temp.event_of('loop', 'created'));
SELECT pg_temp.ca09_retry(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca09_claim_one(pg_temp.ca09_id('ev'))));
-- Full jitter can make the retry due at once, so this check needs a fixed time.
UPDATE public.notification_outbox SET next_attempt_at = clock_timestamp() + interval '1 minute' WHERE id = pg_temp.ca09_id('ev');
SELECT is(pg_temp.ca09_claim() -> 'events', '[]'::jsonb, '[CA09-T10] a scheduled retry is not due before its next attempt time');
DO $crash$
BEGIN
  UPDATE public.notification_outbox SET next_attempt_at = NULL, attempt_count = 0, last_error_code = NULL WHERE id = pg_temp.ca09_id('ev');
  FOR n IN 1..5 LOOP
    PERFORM pg_temp.ca09_claim_one(pg_temp.ca09_id('ev'));
    PERFORM pg_temp.ca09_expire_lease(pg_temp.ca09_id('ev'));
  END LOOP;
END
$crash$;
SELECT is(pg_temp.st(pg_temp.ca09_id('ev')), 'claimed:5:-:lease', '[CA09-T08,CA09-T10] five crashed claims use the whole attempt budget');
SELECT ok(
  pg_temp.ca09_claim() = '{"events": [], "exhausted": 1}'::jsonb
  AND pg_temp.st(pg_temp.ca09_id('ev')) = 'failed:5:attempts_exhausted:nolease',
  '[CA09-T10] a crash loop ends as failed with a safe code, never as cancelled');
SELECT pg_temp.inv('cancel2', 'a1');
SELECT pg_temp.ca09_set('ev', pg_temp.event_of('cancel2', 'created'));
INSERT INTO ca34_results VALUES ('codes', pg_temp.ca09_claim_one(pg_temp.ca09_id('ev')));
SELECT ok(
  (SELECT bool_and(r ->> 'sqlstate' = '22023') FROM (VALUES
     (pg_temp.ca09_retry(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('codes')), 'invalid_payload')),
     (pg_temp.ca09_retry(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('codes')), 'someone@example.test')),
     (pg_temp.ca09_fail(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('codes')), 'delivery_error')),
     (pg_temp.ca09_fail(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('codes')), NULL))) v(r))
  AND pg_temp.st(pg_temp.ca09_id('ev')) = 'claimed:1:-:lease',
  '[CA09-T05,CA09-T10] only allowlisted codes of the right class are stored');
SELECT throws_ok(
  format('UPDATE public.notification_outbox SET status = ''failed'', claimed_by = NULL, lease_token = NULL, lease_expires_at = NULL WHERE id = %L', pg_temp.ca09_id('ev')),
  '23514', NULL, '[CA09-T10] failed requires a failure time and a safe code');

-- Cancellation wins when it commits first ------------------------------------------------------------------------------
SELECT pg_temp.inv('cancel', 'a1');
SELECT pg_temp.ca09_set('ev', pg_temp.event_of('cancel', 'created'));
INSERT INTO ca34_results VALUES ('cancel', pg_temp.ca09_claim_one(pg_temp.ca09_id('ev')));
SELECT pg_temp.ca34_revoke('cancel-revoke', '00000000-0000-4000-8202-0000000000c1', pg_temp.ca09_id('cancel'), 'dlv-k-5');
SELECT ok(
  (SELECT bool_and(r = '{"outcome": "cancelled"}'::jsonb) FROM (VALUES
     (pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('cancel')))),
     (pg_temp.ca09_retry(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('cancel')))),
     (pg_temp.ca09_fail(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('cancel'))))) v(r))
  AND pg_temp.st(pg_temp.ca09_id('ev')) = 'cancelled:1:-:nolease' AND pg_temp.ca09_inbox_count(pg_temp.ca09_id('ev')) = 0,
  '[CA09-T11] a claimed event cancelled by the business transition stays cancelled and creates no notification');

-- Inbox insert and acknowledgement are one transaction --------------------------------------------------------------------
SELECT pg_temp.inv('atomic', 'a1');
SELECT pg_temp.ca09_set('ev', pg_temp.event_of('atomic', 'created'));
INSERT INTO ca34_results VALUES ('atomic', pg_temp.ca09_claim_one(pg_temp.ca09_id('ev')));
SELECT pg_temp.ca09_arm('in_app_notifications', 'INSERT');
INSERT INTO ca34_results VALUES ('atomic1', pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('atomic'))));
SELECT pg_temp.ca09_disarm('in_app_notifications');
SELECT pg_temp.ca09_arm('notification_outbox', 'UPDATE');
INSERT INTO ca34_results VALUES ('atomic2', pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('atomic'))));
SELECT pg_temp.ca09_disarm('notification_outbox');
SELECT ok(
  pg_temp.ca09_faulted(pg_temp.ca34_r('atomic1')) AND pg_temp.ca09_faulted(pg_temp.ca34_r('atomic2'))
  AND pg_temp.st(pg_temp.ca09_id('ev')) = 'claimed:1:-:lease' AND pg_temp.ca09_inbox_count(pg_temp.ca09_id('ev')) = 0,
  '[CA09-T15,OPS-002] a fault in the insert or in the acknowledgement leaves neither');
SELECT ok(
  pg_temp.ca09_deliver(pg_temp.ca09_id('ev'), pg_temp.token(pg_temp.ca34_r('atomic'))) = '{"outcome": "delivered"}'::jsonb
  AND pg_temp.ca09_inbox_count(pg_temp.ca09_id('ev')) = 1,
  '[CA09-T06,OUTBOX-07] the same lease recovers after the fault with one visible notification');

SELECT * FROM finish();
ROLLBACK;
