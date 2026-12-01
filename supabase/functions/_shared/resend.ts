import { encodeBase64 } from 'jsr:@std/encoding@1/base64';

export interface EmailInput {
  to: string;
  subject: string;
  html: string;
  attachment?: { filename: string; content: Uint8Array };
  /** Sent as Resend's Idempotency-Key (the outbox row id), so a retried row is never delivered twice. */
  idempotencyKey?: string;
}

/**
 * Sends one email through Resend. Returns {skipped: true} when no API key is configured (local and unconfigured
 * environments never send). Throws on a non-2xx answer, so the caller can retry.
 */
export async function sendEmail(input: EmailInput): Promise<{ id?: string; skipped?: true }> {
  const key = Deno.env.get('RESEND_API_KEY');
  if (!key) return { skipped: true };
  const url = Deno.env.get('RESEND_API_URL') || 'https://api.resend.com/emails';
  const from = Deno.env.get('EMAIL_FROM') || 'IPMAPP <onboarding@resend.dev>';
  const body: Record<string, unknown> = { from, to: [input.to], subject: input.subject, html: input.html };
  if (input.attachment) {
    body.attachments = [{ filename: input.attachment.filename, content: encodeBase64(input.attachment.content) }];
  }
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${key}`,
      'Content-Type': 'application/json',
      ...(input.idempotencyKey ? { 'Idempotency-Key': input.idempotencyKey } : {}),
    },
    body: JSON.stringify(body),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`resend ${res.status}: ${text.slice(0, 300)}`);
  try {
    return { id: JSON.parse(text).id };
  } catch {
    return {};
  }
}
