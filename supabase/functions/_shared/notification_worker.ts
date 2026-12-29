/**
 * CA-09 in-app notification worker logic. Runtime-independent: the database client,
 * clock and logger are injected, so the same code runs in the Edge Function and in tests.
 *
 * The database RPCs are authoritative. They repeat every validation inside the delivery
 * transaction; the checks here reject a bad event before it reaches that transaction.
 */

/** Approved operational baseline (CA-09 contract, section 12). */
export const WORKER_TIMEOUT_MS = 45_000;
export const LEASE_MS = 60_000;
export const BATCH_SIZE = 25;

export type OutboxEvent = {
  outbox_id: string;
  event_id: string;
  channel: string;
  template_key: string;
  resource_type: string;
  resource_id: string;
  payload: unknown;
  attempt_count: number;
  lease_token: string;
  lease_expires_at: string;
};

export type NotificationTemplate = {
  version: number;
  channel: 'in_app';
  resourceType: 'invitation' | 'relationship';
  payloadKey: 'invitation_id' | 'relationship_id';
  presentation: Readonly<{ category: string; action: string }>;
};

function invitationTemplate(action: string): NotificationTemplate {
  return {
    version: 1,
    channel: 'in_app',
    resourceType: 'invitation',
    payloadKey: 'invitation_id',
    presentation: { category: 'coach_athlete_invitation', action },
  };
}

/** Mirrors public.coach_athlete_notification_templates(); a harness suite asserts parity. */
export const TEMPLATES: ReadonlyMap<string, NotificationTemplate> = new Map([
  ['coach_athlete_invitation_created', invitationTemplate('created')],
  ['coach_athlete_invitation_accepted', {
    ...invitationTemplate('accepted'),
    resourceType: 'relationship',
    payloadKey: 'relationship_id',
  }],
  ['coach_athlete_invitation_rejected', invitationTemplate('rejected')],
  ['coach_athlete_invitation_expired', invitationTemplate('expired')],
  ['coach_athlete_invitation_revoked', invitationTemplate('revoked')],
]);

export type PermanentErrorCode =
  | 'unsupported_channel'
  | 'unsupported_template'
  | 'unsupported_resource_type'
  | 'invalid_payload';

const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;

/** Returns null for a supported event, otherwise a safe permanent error code. */
export function validateEvent(event: OutboxEvent): PermanentErrorCode | null {
  if (event.channel !== 'in_app') return 'unsupported_channel';
  const template = TEMPLATES.get(event.template_key);
  if (!template) return 'unsupported_template';
  if (event.resource_type !== template.resourceType) {
    return 'unsupported_resource_type';
  }
  const payload = event.payload;
  if (typeof payload !== 'object' || payload === null || Array.isArray(payload)) {
    return 'invalid_payload';
  }
  const keys = Object.keys(payload);
  if (keys.length !== 1 || keys[0] !== template.payloadKey) return 'invalid_payload';
  const id = (payload as Record<string, unknown>)[template.payloadKey];
  if (typeof id !== 'string' || !UUID.test(id) || id !== event.resource_id) {
    return 'invalid_payload';
  }
  return null;
}

export type RpcResult = { data: unknown; error: { code?: string } | null };
export type Rpc = (
  name: string,
  args: Record<string, unknown>,
  signal: AbortSignal,
) => Promise<RpcResult>;

export type LogEntry = Record<string, string | number | boolean>;

export type WorkerDeps = {
  rpc: Rpc;
  workerId: string;
  log: (entry: LogEntry) => void;
  timeoutMs?: number;
};

export type WorkerSummary = {
  ok: boolean;
  timed_out: boolean;
  expired_invitations: number;
  claimed: number;
  exhausted: number;
  delivered: number;
  duplicate: number;
  cancelled: number;
  lease_lost: number;
  retry_scheduled: number;
  failed: number;
  unprocessed: number;
};

class WorkerTimeout extends Error {}
class RpcFailure extends Error {
  constructor(readonly category: string) {
    super(category);
  }
}

/** Only a SQLSTATE or PostgREST code is kept. Messages may contain row data. */
function safeCategory(code: string | undefined): string {
  return code && /^[A-Z0-9]{5,8}$/.test(code) ? code : 'request_failed';
}

const OUTCOMES = [
  'delivered',
  'duplicate',
  'cancelled',
  'lease_lost',
  'retry_scheduled',
  'failed',
] as const;
type Outcome = typeof OUTCOMES[number];

function readOutcome(data: Record<string, unknown>): Outcome {
  const outcome = OUTCOMES.find((value) => value === data.outcome);
  if (!outcome) throw new RpcFailure('unexpected_response');
  return outcome;
}

export async function runWorker(deps: WorkerDeps): Promise<WorkerSummary> {
  const controller = new AbortController();
  const { signal } = controller;
  const timedOut = new Promise<never>((_, reject) => {
    signal.addEventListener('abort', () => reject(new WorkerTimeout()), { once: true });
  });
  timedOut.catch(() => {});
  const timer = setTimeout(() => controller.abort(), deps.timeoutMs ?? WORKER_TIMEOUT_MS);

  const summary: WorkerSummary = {
    ok: true,
    timed_out: false,
    expired_invitations: 0,
    claimed: 0,
    exhausted: 0,
    delivered: 0,
    duplicate: 0,
    cancelled: 0,
    lease_lost: 0,
    retry_scheduled: 0,
    failed: 0,
    unprocessed: 0,
  };

  // The race also bounds a client that ignores the abort signal.
  const call = async (name: string, args: Record<string, unknown>) => {
    let result: RpcResult;
    try {
      result = await Promise.race([deps.rpc(name, args, signal), timedOut]);
    } catch (error) {
      if (signal.aborted) throw new WorkerTimeout();
      if (error instanceof RpcFailure) throw error;
      throw new RpcFailure('request_failed');
    }
    if (signal.aborted) throw new WorkerTimeout();
    if (result.error) throw new RpcFailure(safeCategory(result.error.code));
    if (typeof result.data !== 'object' || result.data === null) {
      throw new RpcFailure('unexpected_response');
    }
    return result.data as Record<string, unknown>;
  };

  const processEvent = async (event: OutboxEvent): Promise<Outcome> => {
    const lease = { p_outbox_id: event.outbox_id, p_lease_token: event.lease_token };
    const invalid = validateEvent(event);
    if (invalid) {
      deps.log({ event: 'notification_rejected', event_id: event.event_id, code: invalid });
      return readOutcome(
        await call('fail_notification_outbox', { ...lease, p_error_code: invalid }),
      );
    }
    try {
      const result = await call('deliver_notification_outbox', lease);
      const outcome = readOutcome(result);
      if (outcome === 'failed') {
        deps.log({
          event: 'notification_failed',
          event_id: event.event_id,
          code: String(result.error_code),
        });
      }
      return outcome;
    } catch (error) {
      if (!(error instanceof RpcFailure)) throw error;
      deps.log({
        event: 'notification_delivery_error',
        event_id: event.event_id,
        code: error.category,
      });
      return readOutcome(
        await call('retry_notification_outbox', { ...lease, p_error_code: 'delivery_error' }),
      );
    }
  };

  try {
    try {
      const swept = await call('sweep_expired_coach_athlete_invitations', {});
      summary.expired_invitations = Number(swept.expired);
    } catch (error) {
      if (!(error instanceof RpcFailure)) throw error;
      // A failed sweep must not stop delivery of events that already exist.
      summary.ok = false;
      deps.log({ event: 'expiry_sweep_error', code: error.category });
    }

    const claim = await call('claim_notification_outbox', {
      p_worker_id: deps.workerId,
      p_limit: BATCH_SIZE,
    });
    const events = claim.events as OutboxEvent[];
    summary.claimed = events.length;
    summary.exhausted = Number(claim.exhausted);
    summary.unprocessed = events.length;

    for (const event of events) {
      try {
        summary[await processEvent(event)] += 1;
        summary.unprocessed -= 1;
      } catch (error) {
        if (!(error instanceof RpcFailure)) throw error;
        // Neither the outcome nor the retry was recorded: the lease expires and the
        // event is reclaimed.
        summary.ok = false;
        deps.log({
          event: 'notification_unrecorded',
          event_id: event.event_id,
          code: error.category,
        });
      }
    }
  } catch (error) {
    summary.ok = false;
    if (error instanceof WorkerTimeout) {
      summary.timed_out = true;
    } else if (error instanceof RpcFailure) {
      deps.log({ event: 'claim_error', code: error.category });
    } else {
      throw error;
    }
  } finally {
    clearTimeout(timer);
  }

  deps.log({ event: 'worker_run', worker_id: deps.workerId, ...summary });
  return summary;
}

/** Constant-time comparison of the bearer token with the server credential. */
export async function isAuthorizedInvocation(
  authorization: string | null,
  serverCredential: string,
): Promise<boolean> {
  const token = authorization?.match(/^Bearer (\S+)$/)?.[1];
  if (!token || !serverCredential) return false;
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)));
  const [actual, expected] = await Promise.all([digest(token), digest(serverCredential)]);
  let difference = 0;
  for (let i = 0; i < expected.length; i++) difference |= actual[i] ^ expected[i];
  return difference === 0;
}
