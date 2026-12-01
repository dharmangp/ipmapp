-- Stage 6: reports. report_table() gives one generic shape (title, columns, rows, totals) for the app's
-- PDF/Excel export and for the scheduled email PDFs. Schedules are claimed once per period; completing a run
-- queues one email per recipient; the outbox is drained by the send-emails Edge Function.

alter table public.report_runs add column title text;

-- ₹ with Indian digit grouping: 118000.00 rupees → ₹1,18,000. Paise shown only when not whole.
create or replace function public.format_inr(p_paise bigint)
returns text language sql immutable set search_path = ''
as $$
  select case when p_paise < 0 then '−' else '' end || '₹'
    || case when length(r) > 3 then regexp_replace(left(r, length(r) - 3), '(\d)(?=(\d\d)+$)', '\1,', 'g') || ',' || right(r, 3) else r end
    || case when abs(p_paise) % 100 <> 0 then '.' || lpad((abs(p_paise) % 100)::text, 2, '0') else '' end
  from (select (abs(coalesce(p_paise, 0)) / 100)::text as r) x
$$;

create or replace function public.report_table(p_firm uuid, p_kind public.report_kind, p_project uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_spend boolean := public.can_view_spend(p_firm);
  v_acc boolean := public.can_view_accounts(p_firm);
  v_rows jsonb;
  v_out bigint;
  v_in bigint;
  d jsonb;
  s jsonb;
  v_period text := to_char(p_from, 'DD Mon YYYY') || case when p_to is distinct from p_from then ' – ' || to_char(p_to, 'DD Mon YYYY') else '' end;
begin
  if not public.is_core_member(p_firm) or p_from is null or p_to is null or p_to < p_from then
    raise exception 'not_authorized';
  end if;
  if p_kind = 'project_summary' then
    select coalesce(jsonb_agg(jsonb_build_array(p.name, p.status::text, public.project_health(p.id, public.ist_date(now())),
             public.project_progress(p.id) || '%',
             case when v_spend and p.budget_paise is not null then public.format_inr(p.budget_paise) else '' end,
             case when v_spend then public.format_inr((select coalesce(sum(public.head_spent(p.id, h.id)), 0)
                                                       from public.cost_heads h where h.firm_id = p.firm_id)) else '' end,
             case when v_acc then public.format_inr((select coalesce(sum(public.invoice_balance(i.id)), 0) from public.sales_invoices i
                                                     where i.project_id = p.id and i.status = 'issued' and i.kind = 'tax_invoice')) else '' end)
             order by p.name), '[]'::jsonb)
    into v_rows from public.projects p
    where p.firm_id = p_firm and p.status in ('planning', 'active', 'on_hold') and public.can_view_project(p.id)
      and (p_project is null or p.id = p_project);
    return jsonb_build_object('title', 'Project summary', 'subtitle', v_period,
      'columns', jsonb_build_array('Project', 'Status', 'Health', '% complete', 'Budget', 'Spent', 'Balance due'), 'rows', v_rows);
  elsif p_kind = 'spend' then
    if not v_spend then
      raise exception 'not_authorized';
    end if;
    select coalesce(jsonb_agg(jsonb_build_array(p.name, s.name, coalesce(public.format_inr(s.budget_paise), ''), public.format_inr(s.spent_paise),
             case when s.committed_paise > 0 then public.format_inr(s.committed_paise) else '' end, case when s.over then 'Over' else '' end)
             order by p.name, s.name), '[]'::jsonb)
    into v_rows from public.projects p cross join lateral public.project_spend(p.id) s
    where p.firm_id = p_firm and p.status in ('planning', 'active', 'on_hold') and public.can_view_project(p.id)
      and (p_project is null or p.id = p_project) and (s.budget_paise is not null or s.spent_paise > 0);
    return jsonb_build_object('title', 'Spend by project and cost head', 'subtitle', v_period,
      'columns', jsonb_build_array('Project', 'Cost head', 'Budget', 'Spent', 'Ordered, not billed', ''), 'rows', v_rows);
  elsif p_kind = 'payments' then
    if not v_acc then
      raise exception 'not_authorized';
    end if;
    with x as (
      select p.paid_on as on_d, coalesce(v.name, w.name, c.name, ce.trade || ' × ' || ce.headcount, '') as party, p.kind::text as kind,
             coalesce(p.mode::text, '') as mode, coalesce(p.reference, '') as ref, p.amount_paise as out_p, 0::bigint as in_p
      from public.payments p
      left join public.vendors v on v.id = p.vendor_id left join public.workers w on w.id = p.worker_id
      left join public.contractors c on c.id = p.contractor_id left join public.chowk_entries ce on ce.id = p.chowk_entry_id
      where p.firm_id = p_firm and p.status in ('pending_verification', 'confirmed') and p.paid_on between p_from and p_to
        and (p_project is null or p.project_id = p_project)
      union all
      select r.received_on, pr.name || ' (client)', 'receipt', r.mode::text, coalesce(r.reference, r.number), 0, r.amount_paise
      from public.client_receipts r join public.projects pr on pr.id = r.project_id
      where r.firm_id = p_firm and not r.cancelled and r.received_on between p_from and p_to and (p_project is null or r.project_id = p_project))
    select coalesce(jsonb_agg(jsonb_build_array(to_char(on_d, 'DD Mon YYYY'), party, kind, mode, ref,
             case when out_p > 0 then public.format_inr(out_p) else '' end, case when in_p > 0 then public.format_inr(in_p) else '' end)
             order by on_d, party), '[]'::jsonb), coalesce(sum(out_p), 0), coalesce(sum(in_p), 0)
    into v_rows, v_out, v_in from x;
    return jsonb_build_object('title', 'Payments register', 'subtitle', v_period,
      'columns', jsonb_build_array('Date', 'Party', 'Type', 'Mode', 'Reference', 'Paid out', 'Received'), 'rows', v_rows,
      'totals', jsonb_build_array('Total', '', '', '', '', public.format_inr(v_out), public.format_inr(v_in)));
  elsif p_kind = 'attendance' then
    if not (public.has_permission(p_firm, 'payroll.manage') or public.has_permission(p_firm, 'labour.manage')) then
      raise exception 'not_authorized';
    end if;
    select coalesce(jsonb_agg(jsonb_build_array(w.name,
             count(*) filter (where a.day_type in ('present', 'present_ot', 'present_1_5', 'present_2'))::text,
             count(*) filter (where a.day_type in ('half', 'missed_punch_out'))::text,
             count(*) filter (where a.day_type = 'absent')::text,
             coalesce(sum(a.ot_hours) filter (where a.ot_approved), 0)::text) order by w.name), '[]'::jsonb)
    into v_rows from public.workers w join public.attendance_days a on a.worker_id = w.id
    where w.firm_id = p_firm and a.date between p_from and p_to and (p_project is null or a.project_id = p_project)
    group by w.id, w.name;
    return jsonb_build_object('title', 'Attendance summary', 'subtitle', v_period,
      'columns', jsonb_build_array('Person', 'Present', 'Half', 'Absent', 'OT hours'), 'rows', coalesce(v_rows, '[]'::jsonb));
  elsif p_kind = 'dpr' then
    if p_project is null then
      raise exception 'invalid_input';
    end if;
    d := public.get_dpr(p_project, p_from);
    s := d -> 'sections';
    select jsonb_agg(r) into v_rows from (
      select jsonb_build_array('1. Manpower', 'Planned / present', (s -> 'manpower' ->> 'planned') || ' / ' || (s -> 'manpower' ->> 'present')) r
      union all select jsonb_build_array('1. Manpower', 'Note', d ->> 'manpower_note') where d ->> 'manpower_note' is not null
      union all select jsonb_build_array('2. Work done', (x ->> 'activity_code') || ' ' || (x ->> 'activity_name'),
                         (x ->> 'progress_pct') || '%' || coalesce(' · ' || (x ->> 'note'), '')) from jsonb_array_elements(s -> 'work') x
      union all select jsonb_build_array('3. Material received', x ->> 'item', (x ->> 'qty') || ' ' || coalesce(x ->> 'unit', '')) from jsonb_array_elements(s -> 'received') x
      union all select jsonb_build_array('3. Material used', x ->> 'item', (x ->> 'qty') || ' ' || coalesce(x ->> 'unit', '') || coalesce(' · ' || (x ->> 'note'), ''))
                from jsonb_array_elements(s -> 'used') x
      union all select jsonb_build_array('4. Issues', x ->> 'title', x ->> 'status') from jsonb_array_elements(s -> 'issues') x
      union all select jsonb_build_array('4. Hindrances', '', d ->> 'hindrances') where d ->> 'hindrances' is not null
      union all select jsonb_build_array('5. Safety', '', d ->> 'safety') where d ->> 'safety' is not null
      union all select jsonb_build_array('6. Tomorrow', x ->> 'name', x ->> 'kind') from jsonb_array_elements(s -> 'tomorrow') x
      union all select jsonb_build_array('6. Tomorrow', 'Note', d ->> 'tomorrow_note') where d ->> 'tomorrow_note' is not null) q;
    return jsonb_build_object('title', 'Daily progress report · ' || (select name from public.projects where id = p_project),
      'subtitle', to_char(p_from, 'DD Mon YYYY') || ' · ' || (d ->> 'status'),
      'columns', jsonb_build_array('Section', 'Item', 'Detail'), 'rows', coalesce(v_rows, '[]'::jsonb));
  end if;
  raise exception 'invalid_input';
end;
$$;

-- p keys: id?, kind, frequency, project_id, recipients[], send_hour, active.
create or replace function public.upsert_report_schedule(p_firm uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_kind public.report_kind;
  v_freq public.report_frequency;
  v_project uuid := public.try_uuid(v ->> 'project_id');
  v_to text[];
  v_hour int;
  v_active boolean;
begin
  if not public.has_permission(p_firm, 'reports.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  begin
    v_kind := (v ->> 'kind')::public.report_kind;
    v_freq := (v ->> 'frequency')::public.report_frequency;
    v_to := array(select distinct lower(trim(e)) from jsonb_array_elements_text(coalesce(v -> 'recipients', '[]'::jsonb)) e);
    v_hour := coalesce((v ->> 'send_hour')::int, 7);
    v_active := coalesce((v ->> 'active')::boolean, true);
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_kind is null or v_freq is null or cardinality(v_to) not between 1 and 20 or v_hour not between 0 and 23
     or exists (select 1 from unnest(v_to) e where e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')
     or (v_kind = 'dpr' and (v_project is null or v_freq <> 'daily'))
     or (v_kind <> 'dpr' and v_freq = 'daily')
     or (v_project is not null and public.project_firm(v_project) is distinct from p_firm) then
    raise exception 'invalid_input';
  end if;
  if v_id is null then
    insert into public.report_schedules (firm_id, kind, frequency, project_id, recipients, send_hour, active, created_by)
    values (p_firm, v_kind, v_freq, v_project, v_to, v_hour, v_active, auth.uid())
    returning id into v_id;
  else
    update public.report_schedules set kind = v_kind, frequency = v_freq, project_id = v_project, recipients = v_to,
      send_hour = v_hour, active = v_active, created_by = auth.uid()
    where id = v_id and firm_id = p_firm;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.delete_report_schedule(p_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := (select firm_id from public.report_schedules where id = p_id);
begin
  if v_firm is null or not public.has_permission(v_firm, 'reports.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  delete from public.report_schedules where id = p_id;
end;
$$;

create or replace function public.list_report_schedules(p_firm uuid)
returns setof public.report_schedules language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_permission(p_firm, 'reports.manage') then
    raise exception 'not_authorized';
  end if;
  return query select * from public.report_schedules where firm_id = p_firm order by created_at;
end;
$$;

-- The period a run sent at p_now reports on (IST): yesterday, last Monday–Sunday, or last month.
create or replace function public.report_period(p_frequency public.report_frequency, p_now timestamptz)
returns table (period_start date, period_end date) language sql immutable set search_path = ''
as $$
  with d as (select (p_now at time zone 'Asia/Kolkata')::date as today)
  select case p_frequency
           when 'daily' then today - 1
           when 'weekly' then today - (extract(isodow from today)::int - 1) - 7
           else (date_trunc('month', today) - interval '1 month')::date end,
         case p_frequency
           when 'daily' then today - 1
           when 'weekly' then today - (extract(isodow from today)::int - 1) - 1
           else (date_trunc('month', today) - interval '1 day')::date end
  from d
$$;

-- Claims every schedule due at p_now (its send hour has passed today, IST, and its period has no run yet).
-- The report is built with the schedule creator's permissions. Service only.
create or replace function public.claim_due_reports(p_now timestamptz)
returns setof jsonb language plpgsql security definer set search_path = ''
as $$
declare
  s public.report_schedules;
  v_start date;
  v_end date;
  v_run uuid;
  v_table jsonb;
  v_claims text := current_setting('request.jwt.claims', true);
begin
  for s in select * from public.report_schedules
           where active and send_hour <= extract(hour from p_now at time zone 'Asia/Kolkata') order by created_at loop
    select period_start, period_end into v_start, v_end from public.report_period(s.frequency, p_now);
    insert into public.report_runs (firm_id, schedule_id, period_start, period_end)
    values (s.firm_id, s.id, v_start, v_end)
    on conflict (schedule_id, period_start) do nothing
    returning id into v_run;
    continue when v_run is null;
    begin
      perform set_config('request.jwt.claims', json_build_object('sub', s.created_by, 'role', 'authenticated')::text, true);
      v_table := public.report_table(s.firm_id, s.kind, s.project_id, v_start, v_end);
      perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
    exception when others then
      perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
      update public.report_runs set status = 'failed', error = sqlerrm where id = v_run;
      continue;
    end;
    update public.report_runs set title = v_table ->> 'title' where id = v_run;
    return next jsonb_build_object('run_id', v_run, 'schedule_id', s.id, 'firm_id', s.firm_id,
      'firm_name', (select coalesce(legal_name, name) from public.firms where id = s.firm_id),
      'kind', s.kind, 'project_id', s.project_id, 'period_start', v_start, 'period_end', v_end,
      'recipients', to_jsonb(s.recipients), 'table', v_table);
  end loop;
end;
$$;

-- Finishes a run: on success one email per recipient with the PDF attached; otherwise marks it failed.
create or replace function public.complete_report_run(p_run uuid, p_pdf_path text, p_error text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.report_runs;
  s public.report_schedules;
  v_period text;
begin
  select * into r from public.report_runs where id = p_run for update;
  if r.id is null or r.status <> 'claimed' then
    raise exception 'invalid_state';
  end if;
  if p_error is not null or p_pdf_path is null then
    update public.report_runs set status = 'failed', error = coalesce(p_error, 'no pdf') where id = r.id;
    return;
  end if;
  select * into s from public.report_schedules where id = r.schedule_id;
  v_period := to_char(r.period_start, 'DD Mon YYYY') || case when r.period_end <> r.period_start then ' – ' || to_char(r.period_end, 'DD Mon YYYY') else '' end;
  update public.report_runs set status = 'done', pdf_path = p_pdf_path where id = r.id;
  insert into public.email_outbox (firm_id, to_email, subject, html, attachment_path, attachment_name, report_run_id)
  select r.firm_id, e, coalesce(r.title, 'Report') || ' · ' || v_period,
         '<p>' || public.html_escape(coalesce(r.title, 'Report')) || ' for ' || public.html_escape(v_period) || ' is attached.</p>'
         || '<p style="color:#888">Sent by IPMAPP on a schedule set by your firm.</p>',
         p_pdf_path, s.kind || '-' || r.period_start || '.pdf', r.id
  from unnest(s.recipients) e;
end;
$$;

-- Takes up to p_limit queued emails (or ones whose lease ran out) for sending, with a 10-minute lease.
create or replace function public.claim_email_batch(p_limit int)
returns setof public.email_outbox language plpgsql security definer set search_path = ''
as $$
begin
  return query
  update public.email_outbox o set status = 'sending', attempts = o.attempts + 1, lease_until = now() + interval '10 minutes'
  where o.id in (select id from public.email_outbox
                 where status = 'queued' or (status = 'sending' and lease_until < now())
                 order by created_at limit greatest(coalesce(p_limit, 20), 1) for update skip locked)
  returning o.*;
end;
$$;

-- Records a send result. A failure goes back to the queue until the fifth attempt.
create or replace function public.mark_email(p_id uuid, p_status public.outbox_status, p_provider_id text, p_error text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  update public.email_outbox set
    status = case when p_status = 'failed' and attempts < 5 then 'queued'::public.outbox_status else p_status end,
    provider_id = coalesce(p_provider_id, provider_id),
    last_error = case when p_status in ('failed', 'skipped') then p_error else last_error end,
    sent_at = case when p_status = 'sent' then now() else sent_at end,
    lease_until = null
  where id = p_id;
end;
$$;

grant execute on function public.format_inr(bigint) to authenticated;
grant execute on function public.report_table(uuid, public.report_kind, uuid, date, date) to authenticated;
grant execute on function public.upsert_report_schedule(uuid, jsonb) to authenticated;
grant execute on function public.delete_report_schedule(uuid) to authenticated;
grant execute on function public.list_report_schedules(uuid) to authenticated;
grant execute on function public.claim_due_reports(timestamptz) to service_role;
grant execute on function public.complete_report_run(uuid, text, text) to service_role;
grant execute on function public.claim_email_batch(int) to service_role;
grant execute on function public.mark_email(uuid, public.outbox_status, text, text) to service_role;

-- pg_cron → Edge Functions (staging and production). Calls happen only when the vault holds both
-- 'functions_url' and 'service_role_key'; see docs/operations.md.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron')
     and exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_cron;
    create extension if not exists pg_net;
    perform cron.schedule('send-emails', '*/5 * * * *', $cron$
      select net.http_post(
        url := (select decrypted_secret from vault.decrypted_secrets where name = 'functions_url') || '/send-emails',
        headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization',
                   'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key')),
        body := '{}'::jsonb)
      where exists (select 1 from vault.decrypted_secrets where name = 'functions_url')
        and exists (select 1 from vault.decrypted_secrets where name = 'service_role_key')
    $cron$);
    perform cron.schedule('scheduled-reports', '2 * * * *', $cron$
      select net.http_post(
        url := (select decrypted_secret from vault.decrypted_secrets where name = 'functions_url') || '/scheduled-reports',
        headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization',
                   'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key')),
        body := '{}'::jsonb)
      where exists (select 1 from vault.decrypted_secrets where name = 'functions_url')
        and exists (select 1 from vault.decrypted_secrets where name = 'service_role_key')
    $cron$);
  end if;
exception when others then
  raise notice 'report cron not scheduled: %', sqlerrm;
end;
$$;
