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
}

console.log(failures === 0 ? 'ALL FUNCTION CHECKS PASSED' : `${failures} FUNCTION CHECK(S) FAILED`);
process.exit(failures === 0 ? 0 : 1);
