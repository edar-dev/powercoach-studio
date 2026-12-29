import { assert, assertEquals } from 'jsr:@std/assert@1.0.10';
import { BATCH_SIZE, LEASE_MS, TEMPLATES } from './notification_worker.ts';

// The harness exports the registry and policy of the migrated database. Without it this
// test is skipped, and the suite runner treats a skipped test as a failure.
const databaseContract = Deno.env.get('CA09_DATABASE_CONTRACT');

Deno.test({
  name: '[CA09-T01,CA09-T10,OUTBOX-03] worker registry and limits match the database',
  ignore: !databaseContract,
  fn() {
    const contract = JSON.parse(databaseContract!);
    const local = [...TEMPLATES].map(([key, t]) => ({
      template_key: key,
      template_version: t.version,
      channel: t.channel,
      resource_type: t.resourceType,
      payload_key: t.payloadKey,
      presentation: t.presentation,
    }));
    const byKey = (a: { template_key: string }, b: { template_key: string }) =>
      a.template_key.localeCompare(b.template_key);
    assertEquals(contract.templates.sort(byKey), local.sort(byKey));
    assertEquals(contract.batch_size, BATCH_SIZE);
    assertEquals(contract.lease_seconds * 1000, LEASE_MS);
    assert(contract.templates.length === 5);
  },
});
