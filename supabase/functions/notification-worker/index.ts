import { isAuthorizedInvocation, runWorker } from '../_shared/notification_worker.ts';
import { createAdminClient } from '../_shared/supabase_admin.ts';

// Server-to-server only: no CORS headers and no OPTIONS handler. The server credential
// is used solely to call the worker RPCs; it has no table access to the outbox or inbox.
Deno.serve(async (req) => {
  if (req.method !== 'POST') return Response.json({ error: 'method_not_allowed' }, { status: 405 });

  const authorized = await isAuthorizedInvocation(
    req.headers.get('Authorization'),
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );
  if (!authorized) return Response.json({ error: 'forbidden' }, { status: 403 });

  try {
    const client = createAdminClient();
    const summary = await runWorker({
      workerId: `edge-${crypto.randomUUID()}`,
      rpc: async (name, args, signal) => {
        const { data, error } = await client.rpc(name, args).abortSignal(signal);
        return { data, error };
      },
      log: (entry) => console.log(JSON.stringify(entry)),
    });
    return Response.json(summary, { status: summary.ok ? 200 : 503 });
  } catch {
    console.error(JSON.stringify({ event: 'worker_error' }));
    return Response.json({ error: 'internal' }, { status: 500 });
  }
});
