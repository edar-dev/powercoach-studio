-- CA34-MAPPING: CA-04 mapping archive/reactivation lifecycle and cardinality
-- (AC-MAP-01..04, ID-019..ID-021, ID-032 sequential cases). Synthetic fixtures only;
-- the transaction is rolled back.
BEGIN;
\ir helpers/ca34_fixtures.psql
SELECT plan(23);

CREATE TEMP TABLE ca34_ids (k text PRIMARY KEY, id uuid NOT NULL) ON COMMIT DROP;

DO $fixtures$
DECLARE
  c1 uuid := '00000000-0000-4000-8104-0000000000c1';
  c2 uuid := '00000000-0000-4000-8104-0000000000c2';
  p_rel uuid;
  p_main uuid;
  m uuid;
BEGIN
  PERFORM pg_temp.ca34_user(c1, 'ca34.map.coach1@example.test');
  PERFORM pg_temp.ca34_user(c2, 'ca34.map.coach2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8104-0000000000a1', 'ca34.map.a1@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8104-0000000000a2', 'ca34.map.a2@example.test');
  PERFORM pg_temp.ca34_user('00000000-0000-4000-8104-0000000000a3', 'ca34.map.a3@example.test');
  p_rel := pg_temp.ca34_profile('00000000-0000-4000-8104-0000000000a1');
  p_main := pg_temp.ca34_profile('00000000-0000-4000-8104-0000000000a2');
  INSERT INTO ca34_ids VALUES ('p_main', p_main), ('p_other', pg_temp.ca34_profile('00000000-0000-4000-8104-0000000000a3'));

  -- Mapping with an Active relationship (AC-MAP-04).
  PERFORM pg_temp.ca34_customer(c1, 'map-rel');
  m := pg_temp.ca34_mapping(c1, 'map-rel', p_rel);
  PERFORM pg_temp.ca34_relationship(c1, 'map-rel', p_rel, m, 'ca34.map.a1@example.test');
  INSERT INTO ca34_ids VALUES ('m_rel', m);

  -- p_main: one active mapping (map-1) and one archived mapping (map-2) for C1.
  PERFORM pg_temp.ca34_customer(c1, 'map-1');
  PERFORM pg_temp.ca34_customer(c1, 'map-2');
  INSERT INTO ca34_ids VALUES ('m1', pg_temp.ca34_mapping(c1, 'map-1', p_main));
  INSERT INTO ca34_ids VALUES ('m2', pg_temp.ca34_mapping(c1, 'map-2', p_main, true));

  -- Archived mappings whose Customer is archived / deleted / missing.
  PERFORM pg_temp.ca34_customer(c1, 'map-arch', '{"isArchived":true}'::jsonb);
  INSERT INTO ca34_ids VALUES ('m_arch', pg_temp.ca34_mapping(c1, 'map-arch', pg_temp.ca34_profile(
    pg_temp.ca34_user('00000000-0000-4000-8104-0000000000a4', 'ca34.map.a4@example.test')), true));
  PERFORM pg_temp.ca34_customer(c1, 'map-del', '{"isArchived":false}'::jsonb, true);
  INSERT INTO ca34_ids VALUES ('m_del', pg_temp.ca34_mapping(c1, 'map-del', pg_temp.ca34_profile(
    pg_temp.ca34_user('00000000-0000-4000-8104-0000000000a5', 'ca34.map.a5@example.test')), true));
  INSERT INTO ca34_ids VALUES ('m_gone', pg_temp.ca34_mapping(c1, 'map-gone', pg_temp.ca34_profile(
    pg_temp.ca34_user('00000000-0000-4000-8104-0000000000a6', 'ca34.map.a6@example.test'))));
END
$fixtures$;

CREATE FUNCTION pg_temp.mid(p_key text) RETURNS uuid LANGUAGE sql AS $$ SELECT id FROM ca34_ids WHERE k = p_key $$;
CREATE FUNCTION pg_temp.mrow(p_key text) RETURNS jsonb LANGUAGE sql AS $$
  SELECT to_jsonb(m) FROM public.coach_customer_athlete_mappings m WHERE m.id = pg_temp.mid(p_key)
$$;
INSERT INTO ca34_results (k, r) SELECT 'm_rel-before', pg_temp.mrow('m_rel');
INSERT INTO ca34_results (k, r) SELECT 'm1-before', pg_temp.mrow('m1');
INSERT INTO ca34_results (k, r)
SELECT 'rel-before', to_jsonb(r) FROM public.coach_athlete_relationships r WHERE r.mapping_id = pg_temp.mid('m_rel');

-- Archive ----------------------------------------------------------------------------------
SELECT pg_temp.ca34_snap('rel');
SELECT pg_temp.ca34_archive('rel', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m_rel'), 'map-k-rel');
SELECT ok(
  pg_temp.ca34_code('rel') NOT IN ('archived', 'already_archived') AND pg_temp.ca34_code('rel') NOT LIKE 'ERROR%'
  AND pg_temp.mrow('m_rel') = pg_temp.ca34_r('m_rel-before'),
  '[AC-MAP-04] a mapping referenced by an Active relationship cannot be archived; row unchanged');
SELECT is(pg_temp.ca34_code('rel'), 'relationship_must_be_revoked_first',
  '[AC-MAP-04,RTI §8] archive refusal uses the contract outcome relationship_must_be_revoked_first');
SELECT ok(
  pg_temp.ca34_delta('rel') = pg_temp.ca34_expect('{"audit_events":1,"idempotency":1}')
  AND (SELECT to_jsonb(r) FROM public.coach_athlete_relationships r WHERE r.mapping_id = pg_temp.mid('m_rel'))
      = pg_temp.ca34_r('rel-before')
  AND (SELECT outcome FROM public.coach_athlete_audit_events
       WHERE resource_id = pg_temp.mid('m_rel') AND event_type = 'mapping_archive') = 'relationship_must_be_revoked_first',
  '[D-4,AC-MAP-04] refused archive leaves mapping and Active relationship identical; only its audit row and receipt are written');

SELECT pg_temp.ca34_snap('arch');
SELECT pg_temp.ca34_archive('arch', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m1'), 'map-k-arch');
SELECT ok(
  pg_temp.ca34_code('arch') = 'archived'
  AND pg_temp.ca34_delta('arch') = pg_temp.ca34_expect('{"mappings_active":-1,"audit_events":1,"idempotency":1}')
  AND (SELECT archived_at IS NOT NULL AND archived_by = '00000000-0000-4000-8104-0000000000c1'
       FROM public.coach_customer_athlete_mappings WHERE id = pg_temp.mid('m1')),
  '[ID-032,AC-MAP-04] Coach archives the same mapping row with actor/time; nothing is deleted');
SELECT pg_temp.ca34_archive('arch-again', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m1'), 'map-k-arch-again');
SELECT is(pg_temp.ca34_code('arch-again'), 'already_archived', '[ID-032] archiving an archived mapping is a stable no-op outcome');

SELECT pg_temp.ca34_snap('foreign');
SELECT pg_temp.ca34_archive('arch-other', '00000000-0000-4000-8104-0000000000c2', pg_temp.mid('m2'), 'map-k-arch-other');
SELECT pg_temp.ca34_archive('arch-missing', '00000000-0000-4000-8104-0000000000c1', '00000000-0000-4000-8104-00000000dead', 'map-k-arch-missing');
SELECT pg_temp.ca34_snap('react-other');
SELECT pg_temp.ca34_reactivate('react-other', '00000000-0000-4000-8104-0000000000c2', pg_temp.mid('m2'), 'map-k-react-other');
INSERT INTO ca34_snapshots (k, v) VALUES ('react-other-after', pg_temp.ca34_counts());
SELECT pg_temp.ca34_snap('react-missing');
SELECT pg_temp.ca34_reactivate('react-missing', '00000000-0000-4000-8104-0000000000c1', '00000000-0000-4000-8104-00000000dead', 'map-k-react-missing');
SELECT ok(
  pg_temp.ca34_code('arch-other') = 'mapping_unavailable' AND pg_temp.ca34_code('react-other') = 'mapping_unavailable',
  '[SEC-002] another Coach cannot archive or reactivate the mapping');
SELECT ok(
  pg_temp.ca34_r('arch-missing') = pg_temp.ca34_r('arch-other') - 'mapping_id'
  AND pg_temp.ca34_code('arch-missing') = 'mapping_unavailable',
  '[ID-034] archive of an unknown mapping is indistinguishable from another Coach''s mapping');
SELECT is(pg_temp.ca34_code('react-missing'), 'mapping_unavailable',
  '[ID-034] reactivation of an unknown mapping is indistinguishable from another Coach''s mapping');
SELECT ok(
  pg_temp.ca34_r('react-missing') = pg_temp.ca34_r('react-other')
  AND pg_temp.ca34_r('react-missing') = '{"code": "mapping_unavailable"}'::jsonb,
  '[D-5,ID-034] missing and foreign mapping reactivation return byte-identical responses');
SELECT is(pg_temp.ca34_delta('react-missing'), pg_temp.ca34_expect(),
  '[D-5,ID-034] reactivation of a missing mapping writes no row in any table (no audit, no receipt)');
SELECT is(pg_temp.ca34_snapv('react-other-after'), pg_temp.ca34_snapv('react-other'),
  '[D-5,SEC-002] reactivation of another Coach''s mapping writes no row in any table');
SELECT is(pg_temp.ca34_delta('foreign'), pg_temp.ca34_expect(),
  '[SEC-002,ID-034] foreign/unknown mapping commands write nothing, not even audit or receipts');

DELETE FROM public.coach_entities WHERE user_id = '00000000-0000-4000-8104-0000000000c1' AND id = 'map-gone';
SELECT pg_temp.ca34_archive('arch-gone', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m_gone'), 'map-k-arch-gone');
SELECT ok(
  pg_temp.ca34_code('arch-gone') = 'archived'
  AND (SELECT archived_at IS NOT NULL FROM public.coach_customer_athlete_mappings WHERE id = pg_temp.mid('m_gone')),
  '[RTI §5] mapping archival remains possible after the historical Customer row is gone');

-- Reactivate ---------------------------------------------------------------------------------
SELECT pg_temp.ca34_snap('react');
SELECT pg_temp.ca34_reactivate('react', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m1'), 'map-k-react');
SELECT ok(
  pg_temp.ca34_code('react') = 'reactivated'
  AND pg_temp.ca34_delta('react') = pg_temp.ca34_expect('{"mappings_active":1,"audit_events":1,"idempotency":1}')
  AND (pg_temp.mrow('m1') - 'archived_at' - 'archived_by') = (pg_temp.ca34_r('m1-before') - 'archived_at' - 'archived_by')
  AND (SELECT archived_at IS NULL AND archived_by IS NULL FROM public.coach_customer_athlete_mappings WHERE id = pg_temp.mid('m1')),
  '[AC-MAP-03,ID-019] exact archived mapping is reactivated in place with the same ID and tuple');
SELECT pg_temp.ca34_reactivate('react-active', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m1'), 'map-k-react-active');
SELECT is(pg_temp.ca34_code('react-active'), 'already_active', '[AC-MAP-03] reactivating an active mapping reports already_active');

SELECT pg_temp.ca34_snap('react-conflict');
SELECT pg_temp.ca34_reactivate('react-conflict', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m2'), 'map-k-react-conflict');
SELECT ok(
  pg_temp.ca34_code('react-conflict') = 'active_mapping_exists'
  AND (pg_temp.ca34_delta('react-conflict') ->> 'mappings_active')::int = 0
  AND (SELECT archived_at IS NOT NULL FROM public.coach_customer_athlete_mappings WHERE id = pg_temp.mid('m2')),
  '[AC-MAP-02,ID-021] a second non-archived mapping for the same Coach/Athlete is refused');

SELECT pg_temp.ca34_snap('react-cust');
SELECT pg_temp.ca34_reactivate('react-arch', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m_arch'), 'map-k-react-arch');
SELECT pg_temp.ca34_reactivate('react-del', '00000000-0000-4000-8104-0000000000c1', pg_temp.mid('m_del'), 'map-k-react-del');
SELECT ok(
  pg_temp.ca34_code('react-arch') = 'customer_unavailable' AND pg_temp.ca34_code('react-del') = 'customer_unavailable'
  AND (pg_temp.ca34_delta('react-cust') ->> 'mappings_active')::int = 0,
  '[AC-CUST-01] reactivation requires a current, non-deleted, non-archived Customer');

-- Database backstops ---------------------------------------------------------------------------
SELECT throws_ok(
  format($$INSERT INTO public.coach_customer_athlete_mappings (coach_user_id, customer_id, athlete_profile_id)
           VALUES ('00000000-0000-4000-8104-0000000000c1', 'map-1', %L)$$, pg_temp.mid('p_other')),
  '23505', NULL, '[AC-MAP-01] the same Coach/Customer can never be bound to a second Athlete across history');
SELECT throws_ok(
  format($$INSERT INTO public.coach_customer_athlete_mappings (coach_user_id, customer_id, athlete_profile_id)
           VALUES ('00000000-0000-4000-8104-0000000000c1', 'map-new', %L)$$, pg_temp.mid('p_main')),
  '23505', NULL, '[AC-MAP-02] at most one non-archived mapping per Coach/Athlete');
SELECT throws_ok(
  format($$UPDATE public.coach_customer_athlete_mappings SET athlete_profile_id = %L WHERE id = %L$$,
         pg_temp.mid('p_other'), pg_temp.mid('m2')),
  '23514', 'mapping_identity_immutable', '[AC-MAP-01] mapping Athlete cannot be rebound');
SELECT throws_ok(
  format($$UPDATE public.coach_customer_athlete_mappings SET customer_id = 'map-x' WHERE id = %L$$, pg_temp.mid('m2')),
  '23514', 'mapping_identity_immutable', '[AC-MAP-01] mapping Customer cannot be rebound');
SELECT throws_ok(
  format($$UPDATE public.coach_customer_athlete_mappings SET archived_at = NULL, archived_by = NULL WHERE id = %L$$, pg_temp.mid('m2')),
  '42501', 'mapping_reactivation_not_authorized', '[AC-MAP-03] reactivation outside the server RPC is refused');
SELECT is(pg_temp.ca34_rpc('00000000-0000-4000-8104-0000000000c1',
    format($$UPDATE public.coach_customer_athlete_mappings SET archived_at = now() WHERE id = %L RETURNING to_jsonb(id)$$, pg_temp.mid('m1'))) ->> 'sqlstate',
  '42501', '[SEC-008,ID-033] Coach cannot archive by direct table DML');

SELECT * FROM finish();
ROLLBACK;
