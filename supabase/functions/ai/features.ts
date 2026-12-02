import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';
import { draft, type Meter } from '../_shared/claude.ts';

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

export const features: Record<string, Feature> = { project_setup: projectSetup, bill };
