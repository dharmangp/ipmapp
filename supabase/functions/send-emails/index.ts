// Drains the email outbox through Resend. Called by pg_cron every 5 minutes with the service role key.
import { json, requireService, serviceClient } from '../_shared/client.ts';
import { drainOutbox } from '../_shared/outbox.ts';

Deno.serve(async (req) => {
  const denied = requireService(req);
  if (denied) return denied;
  try {
    return json(await drainOutbox(serviceClient()));
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
