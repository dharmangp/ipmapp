-- Stage 7B: BOQ import into activities (or sub-tasks), Measurement Book with progress sync, change orders, summary.

-- Adds an activity (or a sub-task) without the manage-project check; callers check boq.manage. Internal.
create or replace function public.insert_boq_activity(p_phase uuid, p_parent uuid, p_name text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  ph public.project_phases;
  v_parent public.activities;
  v_code text;
  v_pos int;
  v_start date;
  v_id uuid;
begin
  select * into ph from public.project_phases where id = p_phase;
  select (coalesce(max(code::int) filter (where code ~ '^\d+$'), 0) + 1)::text into v_code
  from public.activities where project_id = ph.project_id;
  if p_parent is not null then
    select * into v_parent from public.activities where id = p_parent;
    v_pos := coalesce((select max(position) from public.activities where parent_id = p_parent), 0) + 1;
    v_start := v_parent.planned_start;
  else
    v_pos := coalesce((select max(position) from public.activities where phase_id = p_phase and parent_id is null), 0) + 1;
    v_start := coalesce((select max(planned_end) + 1 from public.activities where phase_id = p_phase),
                        (select start_date from public.projects where id = ph.project_id));
  end if;
  insert into public.activities (firm_id, project_id, phase_id, parent_id, code, name, position, default_days, planned_start, planned_end)
  values (ph.firm_id, ph.project_id, p_phase, p_parent, v_code, left(trim(p_name), 200), v_pos, 1, v_start, v_start)
  returning id into v_id;
  return v_id;
end;
$$;

-- boq.manage on a visible project; returns the firm. Internal.
create or replace function public.assert_boq_manager(p_project uuid)
returns uuid language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
begin
  if v_firm is null or not public.can_view_project(p_project) or not public.has_permission(v_firm, 'boq.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  return v_firm;
end;
$$;

-- Contract qty (with approved change orders) and measured qty of a line. Internal.
create or replace function public.boq_line_qtys(p_line uuid, out contract_qty numeric, out measured_qty numeric, out billed_qty numeric)
language sql stable security definer set search_path = ''
as $$
  select l.qty + coalesce((select sum(v.qty_change) from public.variations v where v.boq_line_id = l.id and v.status = 'approved'), 0),
         coalesce((select sum(e.qty) from public.mb_entries e where e.boq_line_id = l.id), 0),
         coalesce((select sum(il.qty) from public.sales_invoice_lines il join public.sales_invoices i on i.id = il.invoice_id
                   where il.boq_line_id = l.id and i.status <> 'cancelled'), 0)
  from public.boq_lines l where l.id = p_line
$$;

-- Moves the line's activity to min(100, measured / contract) and in_progress / done. Internal.
create or replace function public.sync_boq_progress(p_line uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  l public.boq_lines;
  q record;
  v_pct int;
begin
  select * into l from public.boq_lines where id = p_line;
  if l.activity_id is null then
    return;
  end if;
  select * into q from public.boq_line_qtys(p_line);
  v_pct := case when q.contract_qty <= 0 then 100 else least(100, round(q.measured_qty / q.contract_qty * 100))::int end;
  update public.activities set progress_pct = v_pct,
    status = case when v_pct >= 100 then 'done' when v_pct > 0 then 'in_progress' else status end::public.activity_status,
    actual_start = case when v_pct > 0 then coalesce(actual_start, public.ist_date(now())) else actual_start end,
    actual_end = case when v_pct >= 100 then coalesce(actual_end, public.ist_date(now())) else null end
  where id = l.activity_id;
end;
$$;

-- p: target {kind: activity | phase | new_phase, id?}, lines [{code, item, category, description, room, unit, qty, rate_paise?, amount_paise?}].
create or replace function public.import_boq(p_project uuid, p jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_boq_manager(p_project);
  v jsonb := coalesce(p, '{}');
  v_kind text := v -> 'target' ->> 'kind';
  v_target uuid := public.try_uuid(v -> 'target' ->> 'id');
  v_phase uuid;
  v_parent uuid;
  r record;
  v_qty numeric;
  v_rate bigint;
  v_amount bigint;
  v_item text;
  v_unit text;
  v_line uuid;
  v_pos int := coalesce((select max(position) from public.boq_lines where project_id = p_project), 0);
  v_inserted int := 0;
  v_invalid jsonb := '[]';
  v_mismatch jsonb := '[]';
begin
  if v_kind = 'activity' then
    select phase_id, id into v_phase, v_parent from public.activities where id = v_target and project_id = p_project and parent_id is null;
  elsif v_kind = 'phase' then
    select id into v_phase from public.project_phases where id = v_target and project_id = p_project;
  elsif v_kind = 'new_phase' then
    select id into v_phase from public.project_phases where project_id = p_project and name = 'BOQ items' order by position limit 1;
    if v_phase is null then
      insert into public.project_phases (firm_id, project_id, position, name)
      values (v_firm, p_project, coalesce((select max(position) from public.project_phases where project_id = p_project), 0) + 1, 'BOQ items')
      returning id into v_phase;
    end if;
  end if;
  if v_phase is null or jsonb_typeof(coalesce(v -> 'lines', '[]'::jsonb)) <> 'array' then
    raise exception 'invalid_input';
  end if;

  for r in select value as x, ordinality - 1 as i from jsonb_array_elements(v -> 'lines') with ordinality loop
    begin
      v_item := trim(coalesce(r.x ->> 'item', ''));
      v_unit := trim(coalesce(r.x ->> 'unit', ''));
      v_qty := (r.x ->> 'qty')::numeric;
      v_rate := nullif(r.x ->> 'rate_paise', '')::bigint;
      v_amount := nullif(r.x ->> 'amount_paise', '')::bigint;
      if char_length(v_item) not between 1 and 300 or char_length(v_unit) not between 1 and 20 or v_qty is null or v_qty <= 0
         or (v_rate is not null and v_rate < 0) or (v_amount is not null and v_amount < 0) then
        raise exception 'invalid_input';
      end if;
    exception when others then
      v_invalid := v_invalid || to_jsonb(r.i);
      continue;
    end;
    if v_rate is null then
      v_rate := coalesce(round(v_amount / v_qty)::bigint, 0);
    elsif v_amount is not null and abs(round(v_qty * v_rate) - v_amount) > 100 then
      v_mismatch := v_mismatch || jsonb_build_object('row', r.i, 'rate_paise', v_rate, 'amount_paise', v_amount);
    end if;
    v_pos := v_pos + 1;
    insert into public.boq_lines (firm_id, project_id, position, code, item, category, description, room, unit, qty, rate_paise,
                                  amount_paise, created_by)
    values (v_firm, p_project, v_pos, nullif(trim(coalesce(r.x ->> 'code', '')), ''), v_item, nullif(trim(coalesce(r.x ->> 'category', '')), ''),
            nullif(trim(coalesce(r.x ->> 'description', '')), ''), nullif(trim(coalesce(r.x ->> 'room', '')), ''), v_unit, v_qty, v_rate,
            round(v_qty * v_rate)::bigint, auth.uid())
    returning id into v_line;
    update public.boq_lines set activity_id = public.insert_boq_activity(v_phase, v_parent,
      coalesce(nullif(trim(coalesce(r.x ->> 'code', '')), '') || ' ', '') || v_item)
    where id = v_line;
    v_inserted := v_inserted + 1;
  end loop;
  return jsonb_build_object('inserted', v_inserted, 'invalid', v_invalid, 'mismatched', v_mismatch);
end;
$$;

create or replace function public.record_mb_entry(p_line uuid, p_date date, p_qty numeric, p_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  l public.boq_lines;
  v_id uuid;
begin
  select * into l from public.boq_lines where id = p_line;
  if l.id is null or not public.can_view_project(l.project_id) or not public.has_permission(l.firm_id, 'boq.measure') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(l.firm_id, false);
  if p_qty is null or p_qty <= 0 or p_date is null then
    raise exception 'invalid_input';
  end if;
  if p_date > public.ist_date(now()) then
    raise exception 'invalid_dates';
  end if;
  insert into public.mb_entries (firm_id, boq_line_id, measured_on, qty, note, measured_by)
  values (l.firm_id, p_line, p_date, p_qty, nullif(trim(coalesce(p_note, '')), ''), auth.uid())
  returning id into v_id;
  perform public.sync_boq_progress(p_line);
  return v_id;
end;
$$;

create or replace function public.delete_mb_entry(p_entry uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  e public.mb_entries;
  l public.boq_lines;
  q record;
begin
  select * into e from public.mb_entries where id = p_entry;
  select * into l from public.boq_lines where id = e.boq_line_id;
  if e.id is null or not public.can_view_project(l.project_id)
     or not ((e.measured_by = auth.uid() and public.has_permission(l.firm_id, 'boq.measure')) or public.has_permission(l.firm_id, 'boq.manage')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(l.firm_id, false);
  perform 1 from public.boq_lines where id = l.id for update;
  select * into q from public.boq_line_qtys(l.id);
  if q.measured_qty - e.qty < q.billed_qty then
    raise exception 'over_billed';
  end if;
  delete from public.mb_entries where id = p_entry;
  perform public.sync_boq_progress(l.id);
end;
$$;

-- p keys: title?, description, qty_change (non-zero), amount_paise? (default qty_change x rate).
create or replace function public.record_change_order(p_line uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  l public.boq_lines;
  v jsonb := coalesce(p, '{}');
  v_qty numeric;
  v_amount bigint;
  v_id uuid;
begin
  select * into l from public.boq_lines where id = p_line;
  if l.id is null then
    raise exception 'not_authorized';
  end if;
  perform public.assert_boq_manager(l.project_id);
  begin
    v_qty := (v ->> 'qty_change')::numeric;
    v_amount := coalesce(nullif(v ->> 'amount_paise', '')::bigint, round(v_qty * l.rate_paise)::bigint);
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_qty is null or v_qty = 0 then
    raise exception 'invalid_input';
  end if;
  insert into public.variations (firm_id, project_id, activity_id, title, description, amount_paise, status, created_by, boq_line_id, qty_change)
  values (l.firm_id, l.project_id, l.activity_id, left(coalesce(nullif(trim(coalesce(v ->> 'title', '')), ''), 'Change: ' || l.item), 200),
          nullif(trim(coalesce(v ->> 'description', '')), ''), v_amount, 'draft', auth.uid(), l.id, v_qty)
  returning id into v_id;
  return v_id;
end;
$$;

-- A decided change order on a BOQ line moves the line's contract qty, so its activity's progress is re-synced.
create or replace function public.variation_boq_sync()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.boq_line_id is not null and new.status is distinct from old.status then
    perform public.sync_boq_progress(new.boq_line_id);
  end if;
  return new;
end;
$$;

create trigger variations_boq_sync after update of status on public.variations
for each row execute function public.variation_boq_sync();

create or replace function public.boq_summary(p_project uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_money boolean := public.can_view_project_money(p_project);
  v_lines jsonb;
begin
  if not public.can_view_project(p_project) then
    raise exception 'not_authorized';
  end if;
  select coalesce(jsonb_agg(x.j order by x.position), '[]'::jsonb) into v_lines from (
    select l.position, jsonb_build_object('id', l.id, 'code', l.code, 'item', l.item, 'category', l.category, 'description', l.description,
      'room', l.room, 'unit', l.unit, 'qty', l.qty, 'change_qty', q.contract_qty - l.qty, 'contract_qty', q.contract_qty,
      'measured_qty', q.measured_qty, 'billed_qty', q.billed_qty, 'billable_qty', greatest(q.measured_qty - q.billed_qty, 0),
      'activity_id', l.activity_id,
      'pct', case when q.contract_qty <= 0 then 100 else least(100, round(q.measured_qty / q.contract_qty * 100))::int end,
      'rate_paise', case when v_money then l.rate_paise end,
      'contract_paise', case when v_money then round(q.contract_qty * l.rate_paise)::bigint end,
      'done_paise', case when v_money then round(q.measured_qty * l.rate_paise)::bigint end,
      'billed_paise', case when v_money then round(q.billed_qty * l.rate_paise)::bigint end) j
    from public.boq_lines l cross join lateral public.boq_line_qtys(l.id) q
    where l.project_id = p_project) x;
  return jsonb_build_object('lines', v_lines, 'totals', jsonb_build_object(
    'contract_paise', case when v_money then (select coalesce(sum((e ->> 'contract_paise')::bigint), 0) from jsonb_array_elements(v_lines) e) end,
    'done_paise', case when v_money then (select coalesce(sum((e ->> 'done_paise')::bigint), 0) from jsonb_array_elements(v_lines) e) end,
    'billed_paise', case when v_money then (select coalesce(sum((e ->> 'billed_paise')::bigint), 0) from jsonb_array_elements(v_lines) e) end));
end;
$$;

create or replace function public.list_mb_entries(p_line uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_project((select project_id from public.boq_lines where id = p_line)) then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(e) || jsonb_build_object('by_name', (select full_name from public.profiles where id = e.measured_by))
  from public.mb_entries e where e.boq_line_id = p_line order by e.measured_on desc, e.created_at desc;
end;
$$;

grant execute on function public.import_boq(uuid, jsonb) to authenticated;
grant execute on function public.record_mb_entry(uuid, date, numeric, text) to authenticated;
grant execute on function public.delete_mb_entry(uuid) to authenticated;
grant execute on function public.record_change_order(uuid, jsonb) to authenticated;
grant execute on function public.boq_summary(uuid) to authenticated;
grant execute on function public.list_mb_entries(uuid) to authenticated;
