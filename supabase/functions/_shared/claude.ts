import Anthropic from 'npm:@anthropic-ai/sdk@1.14.0';

/** The model every AI feature uses; effort is set per feature. */
export const MODEL = 'claude-opus-5-5';

/** Claude declined, ran out of room, or answered in a shape we can't use. */
export class AiFailed extends Error {}

/** Tokens and the serving model, summed over every call one request makes. */
export type Meter = { input: number; output: number; model: string };
export const newMeter = (): Meter => ({ input: 0, output: 0, model: MODEL });

type CreateParams = Omit<Anthropic.Beta.MessageCreateParamsNonStreaming, 'model' | 'max_tokens'> & { max_tokens?: number };

/** One Messages call with the shared defaults (model, server-side refusal fallback). Reads ANTHROPIC_API_KEY / ANTHROPIC_BASE_URL. */
export async function create(meter: Meter, params: CreateParams): Promise<Anthropic.Beta.BetaMessage> {
  const r = await new Anthropic().beta.messages.create({
    model: MODEL,
    max_tokens: 16000,
    betas: ['server-side-fallback-2026-07-01'],
    // @ts-ignore: `fallbacks` is newer than some SDK type definitions
    fallbacks: 'default',
    ...params,
  } as Anthropic.Beta.MessageCreateParamsNonStreaming);
  meter.input += (r.usage.input_tokens ?? 0) + (r.usage.cache_read_input_tokens ?? 0) + (r.usage.cache_creation_input_tokens ?? 0);
  meter.output += r.usage.output_tokens ?? 0;
  meter.model = r.model ?? meter.model;
  if (r.stop_reason === 'refusal' || r.stop_reason === 'max_tokens') throw new AiFailed(r.stop_reason);
  return r;
}

/** A single structured draft: the answer must match `schema`. */
export async function draft(
  meter: Meter,
  opts: { system: string | Anthropic.Beta.BetaTextBlockParam[]; content: Anthropic.Beta.BetaContentBlockParam[]; schema: Record<string, unknown>; effort: 'low' | 'medium' | 'high' },
): Promise<Record<string, unknown>> {
  const r = await create(meter, {
    system: opts.system,
    messages: [{ role: 'user', content: opts.content }],
    // @ts-ignore: output_config may be newer than the SDK's beta types
    output_config: { format: { type: 'json_schema', schema: opts.schema }, effort: opts.effort },
  });
  const text = r.content.filter((b) => b.type === 'text').map((b) => (b as { text: string }).text).join('');
  try {
    const v = JSON.parse(text);
    if (v && typeof v === 'object' && !Array.isArray(v)) return v;
  } catch { /* fall through */ }
  throw new AiFailed('bad_json');
}
