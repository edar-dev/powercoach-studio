import { assert, assertEquals } from 'jsr:@std/assert@1.0.10';
import {
  BATCH_SIZE,
  isAuthorizedInvocation,
  LEASE_MS,
  type LogEntry,
  type OutboxEvent,
  type Rpc,
  runWorker,
  TEMPLATES,
  validateEvent,
  WORKER_TIMEOUT_MS,
} from './notification_worker.ts';

const RESOURCE = '11111111-2222-4333-8444-555555555555';
const OTHER = '99999999-2222-4333-8444-555555555555';

function event(partial: Partial<OutboxEvent> = {}): OutboxEvent {
  return {
    outbox_id: crypto.randomUUID(),
    event_id: crypto.randomUUID(),
    channel: 'in_app',
    template_key: 'coach_athlete_invitation_rejected',
    resource_type: 'invitation',
    resource_id: RESOURCE,
    payload: { invitation_id: RESOURCE },
    attempt_count: 1,
    lease_token: crypto.randomUUID(),
    lease_expires_at: new Date(Date.now() + LEASE_MS).toISOString(),
    ...partial,
  };
}

type Call = { name: string; args: Record<string, unknown> };
type Handler = (args: Record<string, unknown>, signal: AbortSignal) => unknown | Promise<unknown>;

/** Scripted RPC client. A handler that throws simulates a transport failure. */
function harness(handlers: Record<string, Handler>, timeoutMs?: number) {
  const calls: Call[] = [];
  const logs: LogEntry[] = [];
  const defaults: Record<string, Handler> = {
    sweep_expired_coach_athlete_invitations: () => ({ expired: 0 }),
    claim_notification_outbox: () => ({ events: [], exhausted: 0 }),
    deliver_notification_outbox: () => ({ outcome: 'delivered' }),
    retry_notification_outbox: () => ({ outcome: 'retry_scheduled' }),
    fail_notification_outbox: () => ({ outcome: 'failed' }),
  };
  const rpc: Rpc = async (name, args, signal) => {
    calls.push({ name, args });
    const value = await ({ ...defaults, ...handlers }[name])(args, signal);
    if (value && typeof value === 'object' && 'dbError' in value) {
      return { data: null, error: { code: String(value.dbError) } };
    }
    return { data: value, error: null };
  };
  return {
    calls,
    logs,
    run: () => runWorker({ rpc, workerId: 'edge-test', log: (e) => logs.push(e), timeoutMs }),
  };
}

const claimOf = (...events: OutboxEvent[]) => () => ({ events, exhausted: 0 });
const names = (calls: Call[]) => calls.map((c) => c.name);

Deno.test('[CA09-T10] approved operational constants', () => {
  assertEquals([WORKER_TIMEOUT_MS, LEASE_MS, BATCH_SIZE], [45_000, 60_000, 25]);
  assert(WORKER_TIMEOUT_MS < LEASE_MS);
});

Deno.test('[CA09-T01,OUTBOX-03] registry allows exactly the five lifecycle templates', () => {
  assertEquals([...TEMPLATES.keys()].sort(), [
    'coach_athlete_invitation_accepted',
    'coach_athlete_invitation_created',
    'coach_athlete_invitation_expired',
    'coach_athlete_invitation_rejected',
    'coach_athlete_invitation_revoked',
  ]);
  for (const [key, t] of TEMPLATES) {
    assertEquals(t.version, 1);
    assertEquals(Object.keys(t.presentation).sort(), ['action', 'category']);
    assert(key.endsWith(`_${t.presentation.action}`));
  }
});

Deno.test('[CA09-T01,OUTBOX-02] every supported event is recognized', () => {
  for (const [key, t] of TEMPLATES) {
    assertEquals(
      validateEvent(event({
        template_key: key,
        resource_type: t.resourceType,
        payload: { [t.payloadKey]: RESOURCE },
      })),
      null,
    );
  }
});

Deno.test('[CA09-T01] unsupported channel, template and resource type fail closed', () => {
  assertEquals(validateEvent(event({ channel: 'email' })), 'unsupported_channel');
  assertEquals(validateEvent(event({ channel: 'push' })), 'unsupported_channel');
  assertEquals(validateEvent(event({ template_key: 'execution_completed' })), 'unsupported_template');
  assertEquals(validateEvent(event({ template_key: 'constructor' })), 'unsupported_template');
  assertEquals(validateEvent(event({ resource_type: 'relationship' })), 'unsupported_resource_type');
  assertEquals(
    validateEvent(event({ template_key: 'coach_athlete_invitation_accepted' })),
    'unsupported_resource_type',
  );
});

Deno.test('[CA09-T02,OUTBOX-04] malformed payloads are rejected', () => {
  const invalid: unknown[] = [
    null,
    undefined,
    'text',
    7,
    [],
    [RESOURCE],
    {},
    { invitation_id: null },
    { invitation_id: 1 },
    { invitation_id: { id: RESOURCE } },
    { invitation_id: '' },
    { invitation_id: 'not-a-uuid' },
    { invitation_id: OTHER },
    { invitation_id: RESOURCE.toUpperCase().replaceAll('1', 'A') },
    { relationship_id: RESOURCE },
    { invitation_id: RESOURCE, email: 'someone@example.test' },
    { invitation_id: RESOURCE, recipient_user_id: OTHER },
  ];
  for (const payload of invalid) {
    assertEquals(validateEvent(event({ payload })), 'invalid_payload', JSON.stringify(payload));
  }
});

Deno.test('[OUTBOX-02] run sweeps, claims one batch and delivers with the lease token', async () => {
  const a = event();
  const b = event();
  const h = harness({
    sweep_expired_coach_athlete_invitations: () => ({ expired: 3 }),
    claim_notification_outbox: claimOf(a, b),
  });
  const summary = await h.run();
  assertEquals(h.calls, [
    { name: 'sweep_expired_coach_athlete_invitations', args: {} },
    { name: 'claim_notification_outbox', args: { p_worker_id: 'edge-test', p_limit: 25 } },
    {
      name: 'deliver_notification_outbox',
      args: { p_outbox_id: a.outbox_id, p_lease_token: a.lease_token },
    },
    {
      name: 'deliver_notification_outbox',
      args: { p_outbox_id: b.outbox_id, p_lease_token: b.lease_token },
    },
  ]);
  assertEquals(
    [summary.ok, summary.expired_invitations, summary.claimed, summary.delivered, summary.unprocessed],
    [true, 3, 2, 2, 0],
  );
});

Deno.test('[CA09-T02,CA09-T10] invalid event becomes terminal without a delivery attempt', async () => {
  const bad = event({ payload: { invitation_id: OTHER } });
  const h = harness({ claim_notification_outbox: claimOf(bad) });
  const summary = await h.run();
  assertEquals(h.calls.at(-1), {
    name: 'fail_notification_outbox',
    args: {
      p_outbox_id: bad.outbox_id,
      p_lease_token: bad.lease_token,
      p_error_code: 'invalid_payload',
    },
  });
  assert(!names(h.calls).includes('deliver_notification_outbox'));
  assertEquals([summary.failed, summary.delivered, summary.ok], [1, 0, true]);
});

Deno.test('[CA09-T10,OUTBOX-07] database and transport errors are retried as transient', async () => {
  for (
    const deliver of [
      () => ({ dbError: '40001' }),
      () => {
        throw new TypeError('connection reset for someone@example.test');
      },
      () => ({ outcome: 'surprise' }),
      () => null,
    ]
  ) {
    const failing = event();
    const healthy = event();
    const h = harness({
      claim_notification_outbox: claimOf(failing, healthy),
      deliver_notification_outbox: (args) =>
        args.p_outbox_id === failing.outbox_id ? deliver() : { outcome: 'delivered' },
    });
    const summary = await h.run();
    const retry = h.calls.filter((c) => c.name === 'retry_notification_outbox');
    assertEquals(retry, [{
      name: 'retry_notification_outbox',
      args: {
        p_outbox_id: failing.outbox_id,
        p_lease_token: failing.lease_token,
        p_error_code: 'delivery_error',
      },
    }]);
    assertEquals([summary.retry_scheduled, summary.delivered, summary.unprocessed], [1, 1, 0]);
  }
});

Deno.test('[CA09-T09,CA09-T11] every database outcome is counted and never overridden', async () => {
  for (const outcome of ['duplicate', 'cancelled', 'lease_lost', 'failed'] as const) {
    const h = harness({
      claim_notification_outbox: claimOf(event()),
      deliver_notification_outbox: () => ({ outcome, error_code: 'recipient_unresolved' }),
    });
    const summary = await h.run();
    assertEquals(summary[outcome], 1);
    assertEquals(names(h.calls).filter((n) => /retry|fail/.test(n)), []);
  }
});

Deno.test('[CA09-T08] an unrecorded retry leaves the lease to expire and continues', async () => {
  const h = harness({
    claim_notification_outbox: claimOf(event(), event()),
    deliver_notification_outbox: () => ({ dbError: '57P01' }),
    retry_notification_outbox: () => ({ dbError: '57P01' }),
  });
  const summary = await h.run();
  assertEquals([summary.ok, summary.unprocessed, summary.timed_out], [false, 2, false]);
});

Deno.test('[CA09-T14] a failed sweep does not stop delivery and is reported', async () => {
  const h = harness({
    sweep_expired_coach_athlete_invitations: () => ({ dbError: '55P03' }),
    claim_notification_outbox: claimOf(event()),
  });
  const summary = await h.run();
  assertEquals([summary.ok, summary.delivered], [false, 1]);
});

Deno.test('a failed claim ends the run without event calls', async () => {
  const h = harness({ claim_notification_outbox: () => ({ dbError: '42501' }) });
  const summary = await h.run();
  assertEquals([summary.ok, summary.claimed], [false, 0]);
  assertEquals(names(h.calls).length, 2);
});

Deno.test('[CA09-T08] the run stops at its time budget and aborts the request', async () => {
  let aborted = false;
  const h = harness({
    claim_notification_outbox: claimOf(event(), event(), event()),
    deliver_notification_outbox: (_args, signal) => {
      signal.addEventListener('abort', () => aborted = true);
      return new Promise(() => {}); // Ignores the abort signal on purpose.
    },
  }, 50);
  const started = performance.now();
  const summary = await h.run();
  assert(performance.now() - started < 1_000);
  assertEquals([summary.timed_out, summary.ok, summary.unprocessed, aborted], [true, false, 3, true]);
  assertEquals(names(h.calls).filter((n) => n.startsWith('deliver')).length, 1);
  assertEquals(names(h.calls).filter((n) => n.startsWith('retry')).length, 0);
});

Deno.test('[CA09-T05,OUTBOX-06] logs keep only event ids, counts and safe codes', async () => {
  const secret = 'someone@example.test';
  const bad = event({ payload: { invitation_id: RESOURCE, email: secret } });
  const failing = event();
  const h = harness({
    claim_notification_outbox: claimOf(bad, failing),
    deliver_notification_outbox: () => {
      throw new Error(`duplicate key (${secret})`);
    },
  });
  await h.run();
  const text = JSON.stringify(h.logs);
  assert(!text.includes(secret));
  assert(!text.includes(bad.lease_token) && !text.includes(failing.lease_token));
  assert(!text.includes(RESOURCE));
  assert(text.includes(bad.event_id) && text.includes(failing.event_id));
});

Deno.test('invocation requires the exact server credential', async () => {
  assert(await isAuthorizedInvocation('Bearer server-key', 'server-key'));
  for (const header of [null, '', 'server-key', 'Bearer', 'Bearer other', 'Bearer server-key x', 'Basic server-key']) {
    assert(!await isAuthorizedInvocation(header, 'server-key'), String(header));
  }
  assert(!await isAuthorizedInvocation('Bearer x', ''));
});
