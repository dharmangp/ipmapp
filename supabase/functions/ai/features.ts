import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';
import { AiFailed, create, draft, type Meter } from '../_shared/claude.ts';

/** The request is malformed; nothing is sent to Claude. */
export class BadInput extends Error {}

export type Ctx = { user: SupabaseClient; firmId: string; input: Record<string, unknown>; meter: Meter };
export type Feature = { check: (input: Record<string, unknown>) => void; run: (ctx: Ctx) => Promise<Record<string, unknown>> };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const IMAGE_MIMES = ['image/jpeg', 'image/png', 'image/webp'];
const str = (v: unknown, min: number, max: number) => typeof v === 'string' && v.trim().length >= min && v.trim().length <= max;

/** A strict JSON-schema object: every property required, nothing extra. */
const obj = (properties: Record<string, unknown>) =>
  ({ type: 'object', properties, required: Object.keys(properties), additionalProperties: false });
const arr = (items: unknown) => ({ type: 'array', items });
const nullable = (type: string) => ({ anyOf: [{ type }, { type: 'null' }] });

async function rows<T>(q: PromiseLike<{ data: T[] | null; error: { message: string } | null }>): Promise<T[]> {
  const { data, error } = await q;
  if (error) throw new Error(error.message);
  return data ?? [];
}

type FileIn = { mime: string; base64: string };
const isFile = (f: unknown, mimes: string[]): f is FileIn =>
  !!f && typeof f === 'object' && mimes.includes((f as FileIn).mime) && typeof (f as FileIn).base64 === 'string' && (f as FileIn).base64.length > 0;
const fileBlock = (f: FileIn) =>
  f.mime === 'application/pdf'
    ? { type: 'document' as const, source: { type: 'base64' as const, media_type: 'application/pdf' as const, data: f.base64 } }
    : { type: 'image' as const, source: { type: 'base64' as const, media_type: f.mime as 'image/jpeg', data: f.base64 } };

// ---------------------------------------------------------------- project setup

const projectSetup: Feature = {
  check(input) {
    if (!str(input.brief, 10, 4000)) throw new BadInput('brief');
    if (input.template_id != null && !(typeof input.template_id === 'string' && UUID.test(input.template_id))) throw new BadInput('template_id');
  },
  async run({ user, firmId, input, meter }) {
    const tq = user.from('project_templates').select('id').eq('firm_id', firmId);
    const [tpl] = await rows<{ id: string }>(input.template_id ? tq.eq('id', input.template_id as string) : tq.eq('is_default', true));
    if (!tpl) throw new BadInput('template');
    const acts = await rows<{ code: string; name: string; phase_no: number; phase_name: string; optional: boolean; default_days: number }>(
      user.from('template_activities').select('code, name, phase_no, phase_name, optional, default_days').eq('template_id', tpl.id).order('position'));
    const heads = await rows<{ id: string; name: string }>(user.from('cost_heads').select('id, name').eq('firm_id', firmId).order('position'));

    const out = await draft(meter, {
      effort: 'medium',
      system:
        'You plan interior fit-out projects for an Indian interior design firm. From the brief, propose how to adapt the ' +
        "firm's project template: which optional activities to skip, which durations (working days) to change, which extra " +
        'activities to add (with the phase number they belong to), and how to split the budget across the cost heads, in paise ' +
        '(1 rupee = 100 paise; 1 lakh = 1,00,000 rupees). Skip only activities marked optional, unless the brief clearly ' +
        'excludes that work. Use only the activity codes, phase numbers and cost-head ids you are given. When the brief ' +
        'gives a budget, the budget rows must add up to it; when it does not, return no budget rows. Keep notes to a few ' +
        'short sentences on the main assumptions.',
      content: [{
        type: 'text',
        text: `Brief:\n${(input.brief as string).trim()}\n\nTemplate activities:\n${JSON.stringify(acts)}\n\nCost heads:\n${JSON.stringify(heads)}`,
      }],
      schema: obj({
        skip_codes: arr({ type: 'string' }),
        days: arr(obj({ code: { type: 'string' }, days: { type: 'integer' } })),
        add: arr(obj({ phase_no: { type: 'integer' }, name: { type: 'string' }, days: { type: 'integer' } })),
        budget: arr(obj({ cost_head_id: { type: 'string' }, amount_paise: { type: 'integer' } })),
        notes: { type: 'string' },
      }),
    });

    // Keep only what the template and the firm actually have.
    const optional = new Set(acts.filter((a) => a.optional).map((a) => a.code));
    const codes = new Set(acts.map((a) => a.code));
    const phases = new Set(acts.map((a) => a.phase_no));
    const headIds = new Set(heads.map((h) => h.id));
    const days: Record<string, number> = {};
    for (const d of (out.days as { code: string; days: number }[]) ?? []) {
      if (codes.has(d.code) && Number.isInteger(d.days) && d.days >= 1 && d.days <= 365) days[d.code] = d.days;
    }
    return {
      template_id: tpl.id,
      skip_codes: [...new Set((out.skip_codes as string[]) ?? [])].filter((c) => optional.has(c)),
      days,
      add: ((out.add as { phase_no: number; name: string; days: number }[]) ?? [])
        .filter((a) => phases.has(a.phase_no) && str(a.name, 1, 200) && Number.isInteger(a.days) && a.days >= 1 && a.days <= 365)
        .map((a) => ({ phase_no: a.phase_no, name: a.name.trim(), days: a.days })),
      budget: ((out.budget as { cost_head_id: string; amount_paise: number }[]) ?? [])
        .filter((b) => headIds.has(b.cost_head_id) && Number.isInteger(b.amount_paise) && b.amount_paise >= 0),
      notes: typeof out.notes === 'string' ? out.notes : '',
      activities: acts,
      cost_heads: heads,
    };
  },
};

// ---------------------------------------------------------------- bill reading

const bill: Feature = {
  check(input) {
    if (!isFile(input.file, [...IMAGE_MIMES, 'application/pdf'])) throw new BadInput('file');
  },
  async run({ user, firmId, input, meter }) {
    const out = await draft(meter, {
      effort: 'medium',
      system:
        'You read Indian purchase bills (GST tax invoices) for an interior design firm. Copy what the bill says; do not ' +
        'guess. Amounts are in paise (1 rupee = 100 paise). rate_paise is the rate per unit before tax. gst_rate is the ' +
        "line's GST percentage. Use null for a GSTIN or date you cannot read. The date is YYYY-MM-DD.",
      content: [fileBlock(input.file as FileIn), { type: 'text', text: 'Read this purchase bill.' }],
      schema: obj({
        vendor_name: { type: 'string' },
        gstin: nullable('string'),
        bill_no: { type: 'string' },
        bill_date: nullable('string'),
        lines: arr(obj({
          description: { type: 'string' },
          qty: { type: 'number' },
          rate_paise: { type: 'integer' },
          gst_rate: { type: 'integer', enum: [0, 5, 12, 18, 28] },
        })),
        taxable_paise: { type: 'integer' },
        tax_paise: { type: 'integer' },
        total_paise: { type: 'integer' },
      }),
    });
    const gstin = typeof out.gstin === 'string' ? out.gstin.trim().toUpperCase() : null;
    const matches = gstin ? await rows<{ id: string }>(user.from('vendors').select('id').eq('firm_id', firmId).eq('gstin', gstin).limit(2)) : [];
    return { ...out, gstin, vendor_id: matches.length === 1 ? matches[0].id : null };
  },
};

// ---------------------------------------------------------------- DPR draft

/** The caller may not see what they asked about. */
export class Forbidden extends Error {}

const DATE = /^\d{4}-\d{2}-\d{2}$/;
const MAX_DPR_PHOTOS = 6;

function toBase64(buf: ArrayBuffer): string {
  const bytes = new Uint8Array(buf);
  let bin = '';
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}

const dpr: Feature = {
  check(input) {
    if (!(typeof input.project_id === 'string' && UUID.test(input.project_id))) throw new BadInput('project_id');
    if (!(typeof input.date === 'string' && DATE.test(input.date))) throw new BadInput('date');
    if (input.notes != null && !str(input.notes, 0, 2000)) throw new BadInput('notes');
  },
  async run({ user, input, meter }) {
    const { data: report, error } = await user.rpc('get_dpr', { p_project: input.project_id, p_date: input.date });
    if (error) throw error.message === 'not_authorized' ? new Forbidden() : new Error(error.message);

    // The day's site photos (IST day), at most six.
    const from = new Date(`${input.date}T00:00:00+05:30`);
    const to = new Date(from.getTime() + 24 * 3600 * 1000);
    const files = await rows<{ path: string; mime: string }>(
      user.from('project_files').select('path, mime').eq('project_id', input.project_id as string).eq('kind', 'photo')
        .gte('created_at', from.toISOString()).lt('created_at', to.toISOString()).order('created_at').limit(MAX_DPR_PHOTOS));
    const photos = [];
    for (const f of files) {
      if (!IMAGE_MIMES.includes(f.mime)) continue;
      const { data } = await user.storage.from('project-files').download(f.path);
      if (data) photos.push(fileBlock({ mime: f.mime, base64: toBase64(await data.arrayBuffer()) }));
    }

    const out = await draft(meter, {
      effort: 'low',
      system:
        "You draft the daily progress report (DPR) of an interior fit-out site in India. From the day's activity updates, " +
        "attendance, material movements, issues, the site engineer's notes and the site photos, write two short plain-text " +
        'sections: work_done (what was done today, by area or trade) and hindrances (what held work up; empty when nothing ' +
        'did). Use only what the data and photos show. No headings, no markdown.',
      content: [
        ...photos,
        { type: 'text', text: `Report data:\n${JSON.stringify(report)}\n\nSite engineer's notes:\n${(input.notes as string | undefined)?.trim() || '(none)'}` },
      ],
      schema: obj({ work_done: { type: 'string' }, hindrances: { type: 'string' } }),
    });
    return { work_done: String(out.work_done ?? ''), hindrances: String(out.hindrances ?? '') };
  },
};

// ---------------------------------------------------------------- material request

const MAX_CATALOGUE = 800;

const material: Feature = {
  check(input) {
    if (input.project_id != null && !(typeof input.project_id === 'string' && UUID.test(input.project_id))) throw new BadInput('project_id');
    const photos = input.photos ?? [];
    if (!Array.isArray(photos) || photos.length > 4 || !photos.every((p) => isFile(p, IMAGE_MIMES))) throw new BadInput('photos');
    const hasText = str(input.text, 1, 2000);
    if (input.text != null && !hasText) throw new BadInput('text');
    if (!hasText && photos.length === 0) throw new BadInput('empty');
  },
  async run({ user, firmId, input, meter }) {
    const items = await rows<{ id: string; name: string; unit: string }>(
      user.from('catalog_items').select('id, name, unit').eq('firm_id', firmId).eq('active', true).order('name').limit(MAX_CATALOGUE));
    const out = await draft(meter, {
      effort: 'low',
      system: [
        {
          type: 'text',
          text:
            'You turn a site request for materials (a note and/or photos) from an interior fit-out site in India into ' +
            "request lines matched to the firm's catalogue. For each thing asked for, give the catalogue item_id when an item " +
            'clearly matches, otherwise null, plus the name, quantity and unit. Do not invent quantities that are not asked ' +
            'for or visible; use 1 when the count is unclear.\n\nCatalogue (id, name, unit):\n' +
            items.map((i) => `${i.id}\t${i.name}\t${i.unit}`).join('\n'),
          cache_control: { type: 'ephemeral' },
        },
      ],
      content: [
        ...((input.photos as FileIn[] | undefined) ?? []).map(fileBlock),
        { type: 'text', text: `Request:\n${(input.text as string | undefined)?.trim() || '(see photos)'}` },
      ],
      schema: obj({
        lines: arr(obj({ item_id: nullable('string'), name: { type: 'string' }, qty: { type: 'number' }, unit: { type: 'string' } })),
      }),
    });
    const known = new Set(items.map((i) => i.id));
    return {
      lines: ((out.lines as { item_id: string | null; name: string; qty: number; unit: string }[]) ?? []).map((l) => ({
        item_id: l.item_id && known.has(l.item_id) ? l.item_id : null,
        name: String(l.name ?? ''),
        qty: typeof l.qty === 'number' && l.qty > 0 ? l.qty : 1,
        unit: String(l.unit ?? ''),
      })),
    };
  },
};

// ---------------------------------------------------------------- Ask IPMAPP

const ASK_TABLES = [
  'projects', 'activities', 'issues', 'snags', 'variations', 'material_requests', 'purchase_bills', 'payments',
  'sales_invoices', 'client_receipts', 'expenses', 'vendors', 'dprs', 'leads', 'boq_lines',
];
const ASK_OPS = ['eq', 'neq', 'gt', 'gte', 'lt', 'lte', 'ilike', 'is'];
const MAX_TOOL_ROUNDS = 6;
const MAX_HISTORY_TEXT = 4000;
const IDENT = /^[a-z_][a-z0-9_]*$/;
const SELECT = /^\s*(\*|[a-z_][a-z0-9_]*(\s*,\s*[a-z_][a-z0-9_]*)*)\s*$/;

type Query = {
  table: string;
  select: string;
  filters: { column: string; op: string; value: string | number | boolean | null }[];
  order: { column: string; ascending: boolean } | null;
  limit: number;
};

/** Runs one read as the asking user: RLS and column grants decide what comes back; the firm is always fixed. */
async function runQuery(user: SupabaseClient, firmId: string, q: Query): Promise<{ ok: boolean; text: string }> {
  if (!ASK_TABLES.includes(q?.table)) return { ok: false, text: `Unknown table. Use one of: ${ASK_TABLES.join(', ')}` };
  if (typeof q.select !== 'string' || !SELECT.test(q.select)) return { ok: false, text: 'select must be * or a comma-separated list of columns' };
  let b = user.from(q.table).select(q.select).eq('firm_id', firmId);
  for (const f of q.filters ?? []) {
    if (!IDENT.test(f?.column ?? '') || !ASK_OPS.includes(f?.op)) return { ok: false, text: `Bad filter ${JSON.stringify(f)}` };
    b = b.filter(f.column, f.op, f.op === 'is' ? String(f.value) : (f.value as string));
  }
  if (q.order && IDENT.test(q.order.column ?? '')) b = b.order(q.order.column, { ascending: !!q.order.ascending });
  const { data, error } = await b.limit(Math.min(Math.max(Number(q.limit) || 50, 1), 200));
  return error ? { ok: false, text: error.message } : { ok: true, text: JSON.stringify(data) };
}

const ask: Feature = {
  check(input) {
    if (!str(input.question, 3, 500)) throw new BadInput('question');
    const h = input.history ?? [];
    if (!Array.isArray(h) || h.length > 10 || !h.every((m) => (m?.role === 'user' || m?.role === 'assistant') && str(m?.text, 1, 100000))) {
      throw new BadInput('history');
    }
  },
  async run({ user, firmId, input, meter }) {
    const today = new Date(Date.now() + 5.5 * 3600 * 1000).toISOString().slice(0, 10);
    const system =
      "You answer questions about an Indian interior design firm's own projects, money and site work, for one person in " +
      `that firm. Firm id: ${firmId}. Today (IST): ${today}. Use the query tool to read data; it runs with this person's ` +
      'own access, so some tables, rows or columns may be hidden or refused. Answer only from what the queries return; ' +
      "if the data isn't visible to this person, say so plainly. Money columns ending in _paise are in paise: show rupees " +
      '(divide by 100) in Indian format, e.g. ₹1,25,000. Keep answers short and plain, without markdown tables.';
    const tools = [{
      name: 'query',
      description:
        'Read rows from one table of the firm, as the asking person. Filters are ANDed. Returns JSON rows or an error. ' +
        `Tables: ${ASK_TABLES.join(', ')}. Use select "*" first if unsure of the columns.`,
      strict: true,
      input_schema: obj({
        table: { type: 'string', enum: ASK_TABLES },
        select: { type: 'string' },
        filters: arr(obj({ column: { type: 'string' }, op: { type: 'string', enum: ASK_OPS }, value: { anyOf: [{ type: 'string' }, { type: 'number' }, { type: 'boolean' }, { type: 'null' }] } })),
        order: { anyOf: [obj({ column: { type: 'string' }, ascending: { type: 'boolean' } }), { type: 'null' }] },
        limit: { type: 'integer' },
      }),
    }];
    // deno-lint-ignore no-explicit-any
    const messages: any[] = [
      // Earlier answers can be long; only their start is needed for context.
      ...((input.history as { role: string; text: string }[] | undefined) ?? []).map((m) => ({ role: m.role, content: m.text.slice(0, MAX_HISTORY_TEXT) })),
      { role: 'user', content: (input.question as string).trim() },
    ];
    for (let round = 0; round <= MAX_TOOL_ROUNDS; round++) {
      const r = await create(meter, {
        system,
        messages,
        // deno-lint-ignore no-explicit-any
        tools: tools as any,
        // @ts-ignore: output_config may be newer than the SDK's beta types
        output_config: { effort: 'medium' },
      });
      if (r.stop_reason !== 'tool_use') {
        const answer = r.content.filter((b) => b.type === 'text').map((b) => (b as { text: string }).text).join('').trim();
        if (!answer) throw new AiFailed('empty');
        return { answer };
      }
      if (round === MAX_TOOL_ROUNDS) break;
      messages.push({ role: 'assistant', content: r.content });
      const results = [];
      for (const b of r.content) {
        if (b.type !== 'tool_use') continue;
        const res = b.name === 'query' ? await runQuery(user, firmId, b.input as Query) : { ok: false, text: 'Unknown tool' };
        results.push({ type: 'tool_result', tool_use_id: b.id, content: res.text, ...(res.ok ? {} : { is_error: true }) });
      }
      messages.push({ role: 'user', content: results });
    }
    throw new AiFailed('too_many_rounds');
  },
};

export const features: Record<string, Feature> = { project_setup: projectSetup, bill, dpr, material, ask };
