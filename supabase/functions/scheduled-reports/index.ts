// Builds the PDFs of every report schedule that is due, stores them in the private `reports` bucket, queues one
// email per recipient and sends the queue. Called by pg_cron hourly with the service role key.
import { json, requireService, serviceClient } from '../_shared/client.ts';
import { drainOutbox } from '../_shared/outbox.ts';
import { type ReportTable, tablePdf } from '../_shared/pdf.ts';

interface DueRun {
  run_id: string;
  firm_id: string;
  firm_name: string;
  table: ReportTable;
}

Deno.serve(async (req) => {
  const denied = requireService(req);
  if (denied) return denied;
  const db = serviceClient();
  try {
    const { data, error } = await db.rpc('claim_due_reports', { p_now: new Date().toISOString() });
    if (error) throw error;
    let failed = 0;
    const runs = (data ?? []) as DueRun[];
    for (const run of runs) {
      try {
        const pdf = await tablePdf(run.table, run.firm_name);
        const path = `${run.firm_id}/${run.run_id}.pdf`;
        const up = await db.storage.from('reports').upload(path, pdf, { contentType: 'application/pdf', upsert: true });
        if (up.error) throw up.error;
        const done = await db.rpc('complete_report_run', { p_run: run.run_id, p_pdf_path: path, p_error: null });
        if (done.error) throw done.error;
      } catch (e) {
        failed++;
        await db.rpc('complete_report_run', { p_run: run.run_id, p_pdf_path: null, p_error: String(e).slice(0, 500) });
      }
    }
    const emails = await drainOutbox(db);
    return json({ runs: runs.length, failed, emails });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
