import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';
import { sendEmail } from './resend.ts';

interface OutboxRow {
  id: string;
  to_email: string;
  subject: string;
  html: string;
  attachment_path: string | null;
  attachment_name: string | null;
}

async function mark(db: SupabaseClient, id: string, status: string, providerId: string | null, err: string | null) {
  const { error } = await db.rpc('mark_email', { p_id: id, p_status: status, p_provider_id: providerId, p_error: err });
  if (error) console.error(`mark_email ${id} ${status} failed: ${error.message}`);
  return !error;
}

/**
 * Sends up to `limit` queued emails; each is marked sent, skipped (no API key) or failed (retried later, at most 5
 * tries). The outbox id is the provider's idempotency key, so a row re-sent after a lost mark is not delivered twice.
 */
export async function drainOutbox(db: SupabaseClient, limit = 20) {
  const counts = { sent: 0, skipped: 0, failed: 0 };
  const { data, error } = await db.rpc('claim_email_batch', { p_limit: limit });
  if (error) throw error;
  for (const row of (data ?? []) as OutboxRow[]) {
    let result: { id?: string; skipped?: true };
    try {
      let attachment: { filename: string; content: Uint8Array } | undefined;
      if (row.attachment_path) {
        const file = await db.storage.from('reports').download(row.attachment_path);
        if (file.error) throw file.error;
        attachment = { filename: row.attachment_name ?? 'report.pdf', content: new Uint8Array(await file.data.arrayBuffer()) };
      }
      result = await sendEmail({ to: row.to_email, subject: row.subject, html: row.html, attachment, idempotencyKey: row.id });
    } catch (e) {
      await mark(db, row.id, 'failed', null, String(e).slice(0, 500));
      counts.failed++;
      continue;
    }
    if (result.skipped) {
      await mark(db, row.id, 'skipped', null, 'no RESEND_API_KEY');
      counts.skipped++;
    } else {
      await mark(db, row.id, 'sent', result.id ?? null, null);
      counts.sent++;
    }
  }
  return counts;
}
