// Local end-to-end checks for the Edge Functions (send-emails, scheduled-reports).
// Needs the local Supabase stack running. Starts a Resend stub, serves the functions with a test env file,
// seeds a firm with a weekly report schedule, calls the functions and checks the database and the stub.
// Usage: node scripts/test-functions.mjs
import { spawn, execFileSync } from 'node:child_process';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const DOCKER = process.platform === 'win32' ? 'C:\\Program Files\\Docker\\Docker\\resources\\bin\\docker.exe' : 'docker';
const NPX = process.platform === 'win32' ? 'npx.cmd' : 'npx';
const STUB_PORT = 54399;
const TAG = `fn${Date.now()}`;

let failures = 0;
const check = (ok, name, detail = '') => {
  console.log(`${ok ? 'ok    ' : 'FAIL  '} ${name}${ok ? '' : `  ${detail}`}`);
  if (!ok) failures++;
};

// ---- Resend stub ----
const hits = [];
let failNext = 0;
const stub = http.createServer((req, res) => {
  let body = '';
  req.on('data', (c) => (body += c));
  req.on('end', () => {
    if (failNext > 0) {
      failNext--;
      res.writeHead(500, { 'content-type': 'application/json' });
      return res.end('{"message":"stub failure"}');
    }
    const json = JSON.parse(body || '{}');
    hits.push({ auth: req.headers.authorization, idem: req.headers['idempotency-key'], ...json });
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ id: `stub-${hits.length}` }));
  });
});
await new Promise((r) => stub.listen(STUB_PORT, '0.0.0.0', r));

// ---- Anthropic stub: answers /v1/messages from canned drafts, picked by the requested output schema ----
const AI_PORT = 54398;
const aiHits = [];
const aiQueue = []; // functions (body) => partial message, used before the canned drafts
const canned = {};
const aiKind = (b) => {
  const props = Object.keys(b.output_config?.format?.schema?.properties ?? {});
  if (props.includes('skip_codes')) return 'project_setup';
  if (props.includes('vendor_name')) return 'bill';
  if (props.includes('work_done')) return 'dpr';
  if (props.includes('lines')) return 'material';
  return 'ask';
};
const aiStub = http.createServer((req, res) => {
  let body = '';
  req.on('data', (c) => (body += c));
  req.on('end', () => {
    const b = JSON.parse(body || '{}');
    aiHits.push(b);
    const last = JSON.stringify(b.messages?.at(-1)?.content ?? '');
    let reply;
    if (aiQueue.length) reply = aiQueue.shift()(b);
    else if (last.includes('#refuse')) reply = { stop_reason: 'refusal', content: [] };
    else if (last.includes('#badjson')) reply = { stop_reason: 'end_turn', content: [{ type: 'text', text: 'not json' }] };
    else reply = { stop_reason: 'end_turn', content: [{ type: 'text', text: JSON.stringify(canned[aiKind(b)] ?? {}) }] };
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ id: `msg_${aiHits.length}`, type: 'message', role: 'assistant', model: 'claude-opus-5-5',
      stop_sequence: null, stop_details: null, usage: { input_tokens: 100, output_tokens: 20 }, ...reply }));
  });
});
await new Promise((r) => aiStub.listen(AI_PORT, '0.0.0.0', r));

// ---- helpers ----
const statusText = execFileSync(NPX, ['supabase', 'status', '-o', 'json'], { cwd: root, shell: true }).toString();
const status = JSON.parse(statusText.slice(statusText.indexOf('{')));
const API = status.API_URL;
const SERVICE = status.SERVICE_ROLE_KEY;
const psql = (sql) =>
  execFileSync(DOCKER, ['exec', '-i', 'supabase_db_ipmapp', 'psql', '-U', 'postgres', '-d', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'],
    { input: sql }).toString().trim();
const call = async (fn) => {
  const res = await fetch(`${API}/functions/v1/${fn}`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${SERVICE}`, 'Content-Type': 'application/json' },
    body: '{}',
  });
  const text = await res.text();
  try { return { status: res.status, json: JSON.parse(text) }; } catch { return { status: res.status, text }; }
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

let serve;
let serveLog = '';
const edgeContainers = () =>
  execFileSync(DOCKER, ['ps', '-a', '--format', '{{.Names}}']).toString().split(/\s+/).filter((n) => n.includes('edge_runtime'));

async function stopServe() {
  if (serve) {
    try {
      if (process.platform === 'win32') execFileSync('taskkill', ['/PID', String(serve.pid), '/T', '/F'], { stdio: 'ignore' });
      else serve.kill('SIGINT');
    } catch { /* already gone */ }
    serve = undefined;
  }
  for (let i = 0; i < 30 && edgeContainers().length > 0; i++) await sleep(1000);
}

async function startServe(envFile, attempt = 1) {
  await stopServe();
  serve = spawn(NPX, ['supabase', 'functions', 'serve', '--env-file', envFile], { cwd: root, shell: true, stdio: ['ignore', 'pipe', 'pipe'] });
  serveLog = '';
  serve.stdout.on('data', (d) => (serveLog += d));
  serve.stderr.on('data', (d) => (serveLog += d));
  serve.on('exit', (code) => (serveLog += `
[serve exited ${code}]`));
  let last = '';
  for (let i = 0; i < 60; i++) {
    await sleep(2000);
    if (serveLog.includes('[serve exited')) break;
    try {
      const r = await call('send-emails');
      if (r.status === 200) return;
      last = `${r.status} ${r.text ?? JSON.stringify(r.json)}`;
    } catch (e) { last = String(e); }
  }
  if (attempt < 3) return startServe(envFile, attempt + 1);
  throw new Error(`functions did not start: ${last}
${serveLog.slice(-1500)}`);
}

try {
  await startServe('supabase/functions/.env.test');

  // ---- seed: a firm, a payment last week, a weekly schedule due now, one plain email ----
  const seeded = psql(`
    begin;
    select tests.create_user('${TAG}@x.in');
    select tests.authenticate_as(tests.get_user_id('${TAG}@x.in'));
    select set_config('t.f', public.create_firm('Firm ${TAG}', null)::text, false);
    select tests.clear_authentication();
    update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
    insert into public.vendors (id, firm_id, name) values (gen_random_uuid(), current_setting('t.f')::uuid, 'Stub Traders');
    insert into public.payments (firm_id, party, vendor_id, kind, status, amount_paise, paid_on, mode, reference)
    select current_setting('t.f')::uuid, 'vendor', (select id from public.vendors where firm_id = current_setting('t.f')::uuid), 'vendor_bill',
           'confirmed', 1000000, period_start, 'upi', 'UTR-${TAG}' from public.report_period('weekly', now());
    insert into public.report_schedules (firm_id, kind, frequency, recipients, send_hour, created_by)
    values (current_setting('t.f')::uuid, 'payments', 'weekly', array['a-${TAG}@x.in', 'b-${TAG}@x.in'], 0, tests.get_user_id('${TAG}@x.in'));
    insert into public.email_outbox (firm_id, to_email, subject, html) values (current_setting('t.f')::uuid, 'c-${TAG}@x.in', 'Plain', '<p>hi</p>');
    commit;
    select current_setting('t.f');`);
  const firm = seeded.split('\n').pop();
  const mine = () => hits.filter((h) => String(h.to).includes(TAG));

  // ---- scheduled-reports: one run, PDFs to two people, plus the plain email ----
  const r1 = await call('scheduled-reports');
  check(r1.status === 200 && r1.json?.runs === 1, 'scheduled-reports claims one run', JSON.stringify(r1));
  const reportMails = mine().filter((h) => Array.isArray(h.attachments) && h.attachments.length === 1);
  check(reportMails.length === 2, 'two report emails with one attachment each', `${reportMails.length}`);
  const pdfOk = reportMails.every((h) => Buffer.from(h.attachments[0].content, 'base64').subarray(0, 4).toString() === '%PDF');
  check(pdfOk, 'attachments are PDFs');
  check(mine().some((h) => h.subject === 'Plain'), 'the plain email went too');
  check(mine().every((h) => h.auth === 'Bearer test'), 'the API key is sent');
  const keys = mine().map((h) => h.idem);
  check(keys.every((k) => /^[0-9a-f-]{36}$/.test(k ?? '')) && new Set(keys).size === keys.length,
    'each email carries its outbox id as the idempotency key', JSON.stringify(keys));
  const sent = psql(`select count(*) from public.email_outbox where firm_id = '${firm}' and status = 'sent';`);
  check(sent === '3', 'three outbox rows sent', sent);

  const r2 = await call('scheduled-reports');
  check(r2.status === 200 && r2.json?.runs === 0 && mine().length === 3, 'a second call sends nothing new', JSON.stringify(r2));

  // ---- retry after a provider failure ----
  psql(`insert into public.email_outbox (firm_id, to_email, subject, html) values ('${firm}', 'd-${TAG}@x.in', 'Retry', '<p>r</p>');`);
  failNext = 1;
  await call('send-emails');
  const afterFail = psql(`select status || ' ' || attempts from public.email_outbox where to_email = 'd-${TAG}@x.in';`);
  check(afterFail === 'queued 1', 'a failed send goes back to the queue', afterFail);
  await call('send-emails');
  const afterRetry = psql(`select status from public.email_outbox where to_email = 'd-${TAG}@x.in';`);
  check(afterRetry === 'sent', 'and is sent on the next run', afterRetry);

  // ---- ai: auth, limits, project setup, bill reading ----
  const signIn = async (email) => {
    const r = await fetch(`${API}/auth/v1/token?grant_type=password`, {
      method: 'POST', headers: { apikey: status.ANON_KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password: 'password123' }),
    });
    return (await r.json()).access_token;
  };
  const ai = async (token, body) => {
    const res = await fetch(`${API}/functions/v1/ai`, {
      method: 'POST',
      headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), apikey: status.ANON_KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    const text = await res.text();
    try { return { status: res.status, json: JSON.parse(text) }; } catch { return { status: res.status, text }; }
  };
  const aiSeed = psql(`
    begin;
    select tests.create_user('ai-adm-${TAG}@x.in');
    select tests.create_user('ai-se-${TAG}@x.in');
    select tests.authenticate_as(tests.get_user_id('ai-adm-${TAG}@x.in'));
    select set_config('t.f', public.create_firm('AI ${TAG}', null)::text, false);
    select public.invite_member(current_setting('t.f')::uuid, 'ai-se-${TAG}@x.in', null, '{site_engineer}');
    select tests.clear_authentication();
    update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
    commit;
    select current_setting('t.f') || ' ' ||
      (select min(code) from public.template_activities t join public.project_templates p on p.id = t.template_id
        where p.firm_id = current_setting('t.f')::uuid and p.is_default and t.optional) || ' ' ||
      (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid order by position limit 1);`);
  const [aiFirm, optCode, headId] = aiSeed.split('\n').pop().split(' ');
  const adm = await signIn(`ai-adm-${TAG}@x.in`);
  const se = await signIn(`ai-se-${TAG}@x.in`);
  canned.project_setup = {
    skip_codes: [optCode, 'ZZ9'], days: [{ code: optCode, days: 4 }, { code: 'ZZ9', days: 3 }],
    add: [{ phase_no: 3, name: 'Wallpaper', days: 2 }],
    budget: [{ cost_head_id: headId, amount_paise: 1500000 }, { cost_head_id: '00000000-0000-0000-0000-000000000000', amount_paise: 5 }],
    notes: 'Kitchen first',
  };
  canned.bill = {
    vendor_name: 'Shree Traders', gstin: '27AAPFU0939F1ZV', bill_no: 'B-77', bill_date: '2026-11-30',
    lines: [{ description: 'Plywood 18mm', qty: 10, rate_paise: 150000, gst_rate: 18 }],
    taxable_paise: 1500000, tax_paise: 270000, total_paise: 1770000,
  };
  const usageRows = () => psql(`select count(*) || ' ' || count(*) filter (where ok) from public.ai_usage where firm_id = '${aiFirm}';`);

  const noAuth = await ai(null, { feature: 'ask', firm_id: aiFirm, question: 'hi there' });
  check(noAuth.status === 401, 'ai refuses a call without a user token', `${noAuth.status}`);
  const seSetup = await ai(se, { feature: 'project_setup', firm_id: aiFirm, brief: '3BHK, 1400 sqft, budget 18 lakh' });
  check(seSetup.status === 403, 'a site engineer cannot draft a project', JSON.stringify(seSetup));
  const bad = await ai(adm, { feature: 'project_setup', firm_id: aiFirm, brief: 'short' });
  check(bad.status === 400 && usageRows() === '0 0', 'bad input is refused before a slot is used', `${JSON.stringify(bad)} ${usageRows()}`);

  const setup = await ai(adm, { feature: 'project_setup', firm_id: aiFirm, brief: '3BHK, 1400 sqft, modular kitchen, budget 18 lakh' });
  const d = setup.json?.draft ?? {};
  check(setup.status === 200 && JSON.stringify(d.skip_codes) === JSON.stringify([optCode]) && d.days?.[optCode] === 4 && !('ZZ9' in (d.days ?? {}))
    && d.budget?.length === 1 && d.add?.length === 1 && typeof d.template_id === 'string'
    && d.activities?.length > 20 && d.cost_heads?.some((h) => h.id === headId),
    'project setup returns a proposal with unknown codes and heads dropped', JSON.stringify(setup));
  const lastHit = aiHits.at(-1);
  check(lastHit?.model === 'claude-opus-5-5' && lastHit?.fallbacks === 'default' && lastHit?.output_config?.effort === 'medium',
    'Claude is called with the model, fallbacks and effort', JSON.stringify({ m: lastHit?.model, f: lastHit?.fallbacks, o: lastHit?.output_config?.effort }));
  check(aiHits.length === 1, 'one Claude call per draft', `${aiHits.length}`);

  psql(`insert into public.vendors (firm_id, name, gstin) values ('${aiFirm}', 'Shree Traders', '27AAPFU0939F1ZV');`);
  const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
  const bill = await ai(adm, { feature: 'bill', firm_id: aiFirm, file: { mime: 'image/png', base64: png } });
  check(bill.status === 200 && bill.json?.draft?.bill_no === 'B-77' && typeof bill.json?.draft?.vendor_id === 'string',
    'bill reading prefills the bill and matches the vendor by GSTIN', JSON.stringify(bill));
  check(aiHits.at(-1)?.messages?.[0]?.content?.[0]?.type === 'image', 'the bill photo is sent as an image');
  psql(`insert into public.vendors (firm_id, name, gstin) values ('${aiFirm}', 'Shree Traders Two', '27AAPFU0939F1ZV');`);
  const bill2 = await ai(adm, { feature: 'bill', firm_id: aiFirm, file: { mime: 'image/png', base64: png } });
  check(bill2.status === 200 && bill2.json?.draft?.vendor_id === null, 'two vendors with that GSTIN leave the vendor unset', JSON.stringify(bill2));

  const refused = await ai(adm, { feature: 'project_setup', firm_id: aiFirm, brief: 'please #refuse this brief' });
  check(refused.status === 422 && refused.json?.error === 'ai_failed', 'a refusal is reported as ai_failed', JSON.stringify(refused));
  const badJson = await ai(adm, { feature: 'project_setup', firm_id: aiFirm, brief: 'please #badjson this brief' });
  check(badJson.status === 422, 'an unreadable answer is reported as ai_failed', JSON.stringify(badJson));
  check(usageRows() === '5 3', 'every call that passed the limit is logged, failures as not ok', usageRows());
  const tokens = psql(`select coalesce(sum(input_tokens), 0) || ' ' || count(*) filter (where model is null) from public.ai_usage where firm_id = '${aiFirm}';`);
  check(tokens === '500 0', 'tokens are recorded for every call', tokens);

  psql(`update public.plans set ai_monthly_limit = 5 where id = 'starter';`);
  const before = aiHits.length;
  const limited = await ai(adm, { feature: 'project_setup', firm_id: aiFirm, brief: '2BHK refresh, budget 6 lakh' });
  check(limited.status === 429 && limited.json?.error === 'ai_limit_reached' && aiHits.length === before,
    'at the limit the request is refused without calling Claude', JSON.stringify(limited));
  psql(`update public.plans set ai_monthly_limit = 100 where id = 'starter';`);

  // ---- ai: DPR draft, material request, Ask IPMAPP ----
  const proj = psql(`
    begin;
    select tests.authenticate_as(tests.get_user_id('ai-adm-${TAG}@x.in'));
    select set_config('t.p', public.create_project('${aiFirm}', 'AI Site ${TAG}', '{"start_date":"2026-11-02"}')::text, false);
    select tests.clear_authentication();
    commit;
    select current_setting('t.p') || ' ' || (now() at time zone 'Asia/Kolkata')::date;`).split('\n').pop().split(' ');
  const [aiProject, today] = proj;
  const photoPath = `${aiFirm}/projects/${aiProject}/ai-${TAG}.png`;
  const up = await fetch(`${API}/storage/v1/object/project-files/${photoPath}`, {
    method: 'POST', headers: { Authorization: `Bearer ${SERVICE}`, 'Content-Type': 'image/png' }, body: Buffer.from(png, 'base64'),
  });
  check(up.ok, 'test photo uploaded', `${up.status}`);
  psql(`insert into public.project_files (firm_id, project_id, kind, path, name, mime, size_bytes)
        values ('${aiFirm}', '${aiProject}', 'photo', '${photoPath}', 'site.png', 'image/png', 68);`);
  canned.dpr = { work_done: 'Kitchen base units fixed.', hindrances: 'Laminate delivery late.' };
  const dpr = await ai(adm, { feature: 'dpr', firm_id: aiFirm, project_id: aiProject, date: today, notes: 'plumber absent' });
  check(dpr.status === 200 && dpr.json?.draft?.work_done === 'Kitchen base units fixed.' && dpr.json?.draft?.hindrances === 'Laminate delivery late.',
    'the DPR draft returns work done and hindrances', JSON.stringify(dpr));
  const dprHit = aiHits.at(-1);
  check(dprHit?.messages?.[0]?.content?.some((b) => b.type === 'image') && dprHit?.output_config?.effort === 'low',
    'the day\'s photo is sent, at low effort', JSON.stringify(dprHit?.messages?.[0]?.content?.map((b) => b.type)));
  const dprSe = await ai(se, { feature: 'dpr', firm_id: aiFirm, project_id: aiProject, date: today });
  check(dprSe.status === 403 && !dprSe.json?.draft, 'no DPR draft for a project the caller cannot see', JSON.stringify(dprSe));

  const items = psql(`
    insert into public.catalog_items (firm_id, name, unit) values ('${aiFirm}', 'Plywood 18mm BWR', 'sheet') returning id;`).split('\n')[0];
  canned.material = { lines: [
    { item_id: items, name: 'Plywood 18mm BWR', qty: 12, unit: 'sheet' },
    { item_id: '00000000-0000-0000-0000-000000000000', name: 'Edge band 2mm', qty: 50, unit: 'm' },
  ] };
  const mat = await ai(adm, { feature: 'material', firm_id: aiFirm, project_id: aiProject, text: '12 sheets ply and 50 m edge band' });
  check(mat.status === 200 && mat.json?.draft?.lines?.[0]?.item_id === items && mat.json?.draft?.lines?.[1]?.item_id === null,
    'material lines keep known catalogue items and clear unknown ones', JSON.stringify(mat));
  check(JSON.stringify(aiHits.at(-1)?.system ?? '').includes('Plywood 18mm BWR'), 'the catalogue is sent to Claude');
  const matBad = await ai(adm, { feature: 'material', firm_id: aiFirm, project_id: aiProject });
  check(matBad.status === 400, 'a material request needs text or photos', JSON.stringify(matBad));

  psql(`insert into public.purchase_bills (id, firm_id, vendor_id, cost_head_id, bill_no, bill_date, due_date, bill_type, total_paise)
        select gen_random_uuid(), '${aiFirm}', id, '${headId}', 'PB-${TAG}', current_date, current_date, 'gst', 1770000 from public.vendors
        where firm_id = '${aiFirm}' order by name limit 1;`);
  const askWith = (token) => {
    aiQueue.push(() => ({ stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'tu_1', name: 'query',
      input: { table: 'purchase_bills', select: 'bill_no, total_paise', filters: [], order: null, limit: 10 } }] }));
    aiQueue.push(() => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: 'Here is what I found.' }] }));
    return ai(token, { feature: 'ask', firm_id: aiFirm, question: 'What purchase bills are pending?' });
  };
  const toolResult = () => JSON.stringify(aiHits.at(-1)?.messages?.at(-1)?.content ?? []);
  const askAdm = await askWith(adm);
  check(askAdm.status === 200 && askAdm.json?.draft?.answer === 'Here is what I found.' && toolResult().includes('1770000'),
    'Ask runs the query as the admin and answers', `${JSON.stringify(askAdm)} ${toolResult()}`);
  const askSe = await askWith(se);
  check(askSe.status === 200 && toolResult().includes('tool_result') && !toolResult().includes('1770000'),
    'Ask as a site engineer cannot read bill amounts', toolResult());
  check((aiHits.at(-1)?.tools ?? []).length === 1 && aiHits.at(-1)?.tools?.[0]?.name === 'query', 'Ask offers one read-only query tool');
  for (let i = 0; i < 8; i++) { // 6 tool rounds + 1 last call that still asks for a tool
    aiQueue.push(() => ({ stop_reason: 'tool_use', content: [{ type: 'tool_use', id: `tu_l${i}`, name: 'query',
      input: { table: 'projects', select: 'name', filters: [], order: null, limit: 1 } }] }));
  }
  const loop = await ai(adm, { feature: 'ask', firm_id: aiFirm, question: 'Keep looking forever' });
  check(loop.status === 422 && aiQueue.length === 1, 'Ask stops after 6 tool rounds', `${JSON.stringify(loop)} queue=${aiQueue.length}`);
  aiQueue.length = 0;

  // ---- ai: review fixes (CORS for the web app, project budgets hidden from Ask, long history) ----
  const pre = await fetch(`${API}/functions/v1/ai`, {
    method: 'OPTIONS',
    headers: { Origin: 'http://localhost:3000', 'Access-Control-Request-Method': 'POST',
      'Access-Control-Request-Headers': 'authorization,apikey,content-type,x-client-info' },
  });
  const allowHeaders = (pre.headers.get('access-control-allow-headers') ?? '').toLowerCase();
  check(pre.status === 200 && pre.headers.get('access-control-allow-origin') && allowHeaders.includes('authorization')
    && allowHeaders.includes('x-client-info'), 'the browser preflight is answered with CORS headers',
    `${pre.status} ${pre.headers.get('access-control-allow-origin')} ${allowHeaders}`);
  const badCors = await fetch(`${API}/functions/v1/ai`, {
    method: 'POST', headers: { Authorization: `Bearer ${adm}`, apikey: status.ANON_KEY, 'Content-Type': 'application/json', Origin: 'http://localhost:3000' },
    body: JSON.stringify({ feature: 'ask', firm_id: aiFirm, question: 'x' }),
  });
  check(badCors.status === 400 && badCors.headers.get('access-control-allow-origin') === '*',
    'error answers carry CORS headers too, so the web app can read the error', `${badCors.status} ${badCors.headers.get('access-control-allow-origin')}`);

  psql(`update public.projects set budget_paise = 180000000 where id = '${aiProject}';`);
  aiQueue.push(() => ({ stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'tu_b', name: 'query',
    input: { table: 'projects', select: 'name, budget_paise', filters: [], order: null, limit: 10 } }] }));
  aiQueue.push(() => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: 'I cannot see budgets.' }] }));
  const askBudget = await ai(se, { feature: 'ask', firm_id: aiFirm, question: 'What is the budget for AI Site?' });
  check(askBudget.status === 200 && toolResult().includes('"is_error":true') && !toolResult().includes('180000000'),
    'Ask as a site engineer cannot read project budgets', toolResult());

  const longAnswer = 'x'.repeat(6000);
  const askLong = await ai(adm, { feature: 'ask', firm_id: aiFirm, question: 'And the next one?',
    history: [{ role: 'user', text: 'List everything' }, { role: 'assistant', text: longAnswer }] });
  check(askLong.status === 200, 'a long earlier answer in the history does not block the next question', JSON.stringify(askLong).slice(0, 200));
  check(JSON.stringify(aiHits.at(-1)?.messages ?? []).length < 6000, 'long history is clipped before it goes to Claude');

  // ---- no API key: skipped ----
  await startServe('supabase/functions/.env.nokey');
  psql(`insert into public.email_outbox (firm_id, to_email, subject, html) values ('${firm}', 'e-${TAG}@x.in', 'Nokey', '<p>n</p>');`);
  await call('send-emails');
  const skipped = psql(`select status from public.email_outbox where to_email = 'e-${TAG}@x.in';`);
  check(skipped === 'skipped', 'without an API key emails are skipped', skipped);
  check(!mine().some((h) => h.subject === 'Nokey'), 'and nothing reaches the provider');

  const denied = await fetch(`${API}/functions/v1/send-emails`, {
    method: 'POST', headers: { Authorization: `Bearer ${status.ANON_KEY}` }, body: '{}',
  });
  check(denied.status === 401, 'the anon key is refused', `${denied.status}`);
} catch (e) {
  console.error(e);
  failures++;
} finally {
  await stopServe();
  stub.close();
  aiStub.close();
}

console.log(failures === 0 ? 'ALL FUNCTION CHECKS PASSED' : `${failures} FUNCTION CHECK(S) FAILED`);
process.exit(failures === 0 ? 0 : 1);
