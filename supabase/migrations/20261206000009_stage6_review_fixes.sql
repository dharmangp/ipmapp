-- Stage 6 review fixes.
-- 1. The outbox retry cap also holds for rows whose lease ran out (a crashed or timed-out sender).
-- 2. Report runs left 'claimed' by a crashed function are claimed again after 15 minutes.
-- 3. The agreed transport amount is shown only to people with rate, purchase or accounts rights.
-- 4. DPR material use and DPR submit serialise on the firm row, like every Stage 3 stock-reducing write, so a
--    concurrent stock write can't take stock below zero and a use can't slip past a submit's snapshot.

-- 1 ------------------------------------------------------------------------------------------------------------
create or replace function public.claim_email_batch(p_limit int)
returns setof public.email_outbox language plpgsql security definer set search_path = ''
as $$
begin
  update public.email_outbox set status = 'failed', lease_until = null,
    last_error = coalesce(last_error, 'gave up after 5 attempts')
  where status = 'sending' and lease_until < now() and attempts >= 5;
  return query
  update public.email_outbox o set status = 'sending', attempts = o.attempts + 1, lease_until = now() + interval '10 minutes'
  where o.id in (select id from public.email_outbox
                 where status = 'queued' or (status = 'sending' and lease_until < now() and attempts < 5)
                 order by created_at limit greatest(coalesce(p_limit, 20), 1) for update skip locked)
  returning o.*;
end;
$$;

-- 2 ------------------------------------------------------------------------------------------------------------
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
    if v_run is null then
      -- A run still 'claimed' after 15 minutes belongs to a sender that died: take it over.
      update public.report_runs set created_at = now()
      where schedule_id = s.id and period_start = v_start and status = 'claimed' and created_at < now() - interval '15 minutes'
      returning id into v_run;
    end if;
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

-- 3 ------------------------------------------------------------------------------------------------------------
-- Who may see a transport request's agreed amount (as rates on material requests, plus purchase and accounts).
create or replace function public.can_view_transport_amount(p_firm uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select not public.caller_is_free_role(p_firm)
     and (public.has_permission(p_firm, 'rates.view') or public.has_permission(p_firm, 'materials.buy')
          or public.can_view_accounts(p_firm))
$$;

revoke select on public.transport_requests from authenticated, anon;
grant select (id, firm_id, number, project_id, activity_id, kind, status, title, details, from_location, to_location, qty,
              needed_on, days, requested_by, submitted_at, approved_by, approved_at, reject_reason, vendor_id, rider_id,
              pickup_photos, drop_photos, picked_up_at, completed_at, created_at, updated_at)
  on public.transport_requests to authenticated;

create or replace function public.list_transport_requests(p_firm uuid, p_filter text)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_amount boolean := public.can_view_transport_amount(p_firm);
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(t) || jsonb_build_object(
    'amount_paise', case when v_amount then t.amount_paise end,
    'project_name', p.name,
    'activity_name', (select a.name from public.activities a where a.id = t.activity_id),
    'vendor_name', (select v.name from public.vendors v where v.id = t.vendor_id),
    'rider_name', (select pr.full_name from public.profiles pr where pr.id = t.rider_id),
    'requested_by_name', (select pr.full_name from public.profiles pr where pr.id = t.requested_by),
    'mine', t.requested_by = auth.uid())
  from public.transport_requests t join public.projects p on p.id = t.project_id
  where t.firm_id = p_firm and public.can_view_transport(t.id)
    and case coalesce(p_filter, 'all')
          when 'mine' then t.requested_by = auth.uid() or t.rider_id = auth.uid()
          when 'to_approve' then t.status = 'pending_approval' and public.has_permission(p_firm, 'approvals.approve')
          when 'open' then t.status in ('pending_approval', 'approved', 'assigned', 'in_progress')
          else true end
  order by t.created_at desc;
end;
$$;

-- 4 ------------------------------------------------------------------------------------------------------------
create or replace function public.record_material_use(p_project uuid, p_date date, p_item uuid, p_qty numeric, p_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_dpr_writer(p_project, p_date);
  v_id uuid;
begin
  if p_qty is null or p_qty <= 0 or not exists (select 1 from public.catalog_items where id = p_item and firm_id = v_firm) then
    raise exception 'invalid_input';
  end if;
  perform 1 from public.firms where id = v_firm for update; -- serialise stock-reducing writes and DPR submits
  if exists (select 1 from public.dprs where project_id = p_project and date = p_date and status = 'submitted') then
    raise exception 'already_submitted';
  end if;
  if public.stock_qty(p_item, p_project, null) < p_qty then
    raise exception 'insufficient_stock';
  end if;
  insert into public.stock_movements (firm_id, item_id, project_id, qty, kind, reason, created_by, created_at)
  values (v_firm, p_item, p_project, -p_qty, 'consumption', nullif(trim(coalesce(p_note, '')), ''), auth.uid(),
          (p_date + time '12:00') at time zone 'Asia/Kolkata')
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.submit_dpr(p_project uuid, p_date date)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_dpr_writer(p_project, p_date);
  d public.dprs;
begin
  perform 1 from public.firms where id = v_firm for update; -- no material use lands while the snapshot is taken
  insert into public.dprs (firm_id, project_id, date, updated_by) values (v_firm, p_project, p_date, auth.uid())
  on conflict (project_id, date) do nothing;
  select * into d from public.dprs where project_id = p_project and date = p_date for update;
  if d.status = 'submitted' then
    raise exception 'already_submitted';
  end if;
  update public.dprs set status = 'submitted', snapshot = public.dpr_sections(p_project, p_date), submitted_by = auth.uid(),
    submitted_at = now(), updated_by = auth.uid(), updated_at = now()
  where id = d.id;
end;
$$;
