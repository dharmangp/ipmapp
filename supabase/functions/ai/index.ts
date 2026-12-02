// The AI features (spec §6.15). Called from the app with the user's own token, so every read runs under the
// user's RLS. Reserves a usage slot (ai_begin), asks Claude for a draft, records the tokens (ai_finish) and
// returns the draft. It never writes business data: the person reviews the draft and saves it themselves.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { json as plainJson, serviceClient } from '../_shared/client.ts';
import { AiFailed, newMeter } from '../_shared/claude.ts';
import { BadInput, features, Forbidden } from './features.ts';

const MAX_BODY = 12 * 1024 * 1024;

// The web app calls this from the browser, so every answer (errors too) carries CORS headers and the preflight is answered.
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => {
  const r = plainJson(body, status);
  for (const [k, v] of Object.entries(CORS)) r.headers.set(k, v);
  return r;
};
const STATUS: Record<string, number> = { not_authorized: 403, firm_read_only: 403, ai_limit_reached: 429 };

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  const auth = req.headers.get('Authorization') ?? '';
  if (!/^Bearer\s+\S+/i.test(auth)) return json({ error: 'unauthorized' }, 401);
  if (req.method !== 'POST') return json({ error: 'bad_input' }, 405);
  if (Number(req.headers.get('content-length') ?? 0) > MAX_BODY) return json({ error: 'bad_input' }, 400);

  let input: Record<string, unknown>;
  try {
    input = await req.json();
  } catch {
    return json({ error: 'bad_input' }, 400);
  }
  const feature = features[String(input?.feature)];
  const firmId = input?.firm_id;
  if (!feature || typeof firmId !== 'string') return json({ error: 'bad_input' }, 400);
  try {
    feature.check(input);
  } catch (e) {
    if (e instanceof BadInput) return json({ error: 'bad_input' }, 400);
    throw e;
  }

  const user = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: me } = await user.auth.getUser(auth.replace(/^Bearer\s+/i, ''));
  if (!me?.user) return json({ error: 'unauthorized' }, 401);

  const { data: slot, error } = await user.rpc('ai_begin', { p_firm: firmId, p_feature: input.feature });
  if (error) {
    const code = error.message;
    return json({ error: code }, STATUS[code] ?? 400);
  }

  const meter = newMeter();
  let ok = false;
  try {
    const draft = await feature.run({ user, firmId, input, meter });
    ok = true;
    return json({ draft });
  } catch (e) {
    if (e instanceof BadInput) return json({ error: 'bad_input' }, 400);
    if (e instanceof Forbidden) return json({ error: 'not_authorized' }, 403);
    if (!(e instanceof AiFailed)) console.error('ai', input.feature, e);
    return json({ error: 'ai_failed' }, 422);
  } finally {
    const { error: fe } = await serviceClient().rpc('ai_finish', {
      p_id: slot, p_model: meter.model, p_in: meter.input, p_out: meter.output, p_ok: ok,
    });
    if (fe) console.error('ai_finish', fe.message);
  }
});
