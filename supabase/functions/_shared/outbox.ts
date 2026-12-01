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

/** Sends up to `limit` queued emails; each is marked sent, skipped (no API key) or failed (retried later). */
export async function drainOutbox(db: SupabaseClient, limit = 20) {
  const counts = { sent: 0, skipped: 0, failed: 0 };
  const { data, error } = await db.rpc('claim_email_batch', { p_limit: limit });
  if (error) throw error;
  for (const row of (data ?? []) as OutboxRow[]) {
    try {
      let attachment: { filename: string; content: Uint8Array } | undefined;
      if (row.attachment_path) {
        const file = await db.storage.from('reports').download(row.attachment_path);
        if (file.error) throw file.error;
        attachment = { filename: row.attachment_name ?? 'report.pdf', content: new Uint8Array(await file.data.arrayBuffer()) };
      }
      const r = await sendEmail({ to: row.to_email, subject: row.subject, html: row.html, attachment });
      if (r.skipped) {
        await db.rpc('mark_email', { p_id: row.id, p_status: 'skipped', p_provider_id: null, p_error: 'no RESEND_API_KEY' });
        counts.skipped++;
      } else {
        await db.rpc('mark_email', { p_id: row.id, p_status: 'sent', p_provider_id: r.id ?? null, p_error: null });
        counts.sent++;
      }
    } catch (e) {
      await db.rpc('mark_email', { p_id: row.id, p_status: 'failed', p_provider_id: null, p_error: String(e).slice(0, 500) });
      counts.failed++;
    }
  }
  return counts;
}
