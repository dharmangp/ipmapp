-- Stage 6: daily progress report, one per project per day. Sections are assembled from facts other modules
-- already hold (plan, attendance, progress updates, deliveries, issues); material used is entered here and
-- posts stock consumption. Submitting freezes a snapshot; an approver can reopen or share it.

-- The computed sections for a project-day. Internal.
create or replace function public.dpr_sections(p_project uuid, p_date date)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'manpower', jsonb_build_object(
      'planned',
        (select count(*) from public.work_plans where project_id = p_project and date = p_date and (worker_id is not null or contractor_id is not null))
        + coalesce((select sum(chowk_count) from public.work_plans where project_id = p_project and date = p_date), 0),
      'present',
        (select count(*) from public.attendance_days where project_id = p_project and date = p_date
           and day_type not in ('absent', 'week_off', 'holiday', 'paid_leave'))
        + coalesce((select sum(coalesce(headcount_confirmed, headcount)) from public.punches
                    where project_id = p_project and contractor_id is not null and kind = 'in' and public.ist_date(at) = p_date), 0)
        + coalesce((select sum(headcount) from public.chowk_entries where project_id = p_project and date = p_date), 0),
      'rows', coalesce((
        select jsonb_agg(jsonb_build_object('name', r.name, 'kind', r.kind, 'planned', r.planned, 'day_type', r.day_type) order by r.kind, r.name)
        from (
          select coalesce(w.name, c.name) as name, case when w.id is not null then 'worker' else 'contractor' end as kind,
                 bool_or(src = 'plan') as planned, max(day_type) as day_type
          from (
            select 'plan' as src, worker_id, contractor_id, null::text as day_type from public.work_plans
            where project_id = p_project and date = p_date and (worker_id is not null or contractor_id is not null)
            union all
            select 'day', worker_id, contractor_id, day_type::text from public.attendance_days where project_id = p_project and date = p_date
          ) x
          left join public.workers w on w.id = x.worker_id
          left join public.contractors c on c.id = x.contractor_id
          group by coalesce(w.name, c.name), case when w.id is not null then 'worker' else 'contractor' end
          union all
          select trade || ' × ' || headcount, 'chowk', false, 'present' from public.chowk_entries where project_id = p_project and date = p_date
        ) r), '[]'::jsonb)),
    'work', coalesce((
      select jsonb_agg(jsonb_build_object('activity_code', a.code, 'activity_name', a.name, 'status', u.status, 'progress_pct', u.progress_pct,
                                          'note', u.note, 'author', pr.full_name,
                                          'photo_count', (select count(*) from public.project_files f where f.update_id = u.id))
                       order by u.created_at)
      from public.activity_updates u join public.activities a on a.id = u.activity_id
      left join public.profiles pr on pr.id = u.author_id
      where u.project_id = p_project and public.ist_date(u.created_at) = p_date), '[]'::jsonb),
    'received', coalesce((
      select jsonb_agg(jsonb_build_object('item', i.name, 'unit', i.unit, 'qty', m.qty, 'request_number', r.number) order by m.created_at)
      from public.stock_movements m join public.catalog_items i on i.id = m.item_id
      left join public.material_requests r on r.id = m.request_id
      where m.project_id = p_project and m.kind = 'delivery' and public.ist_date(m.created_at) = p_date), '[]'::jsonb),
    'used', coalesce((
      select jsonb_agg(jsonb_build_object('id', m.id, 'item', i.name, 'unit', i.unit, 'qty', -m.qty, 'note', m.reason) order by m.created_at)
      from public.stock_movements m join public.catalog_items i on i.id = m.item_id
      where m.project_id = p_project and m.kind = 'consumption' and public.ist_date(m.created_at) = p_date), '[]'::jsonb),
    'issues', coalesce((
      select jsonb_agg(jsonb_build_object('title', s.title, 'status', s.status, 'owner', pr.full_name,
                                          'raised_today', public.ist_date(s.created_at) = p_date)
                       order by (public.ist_date(s.created_at) = p_date) desc, s.created_at)
      from public.issues s left join public.profiles pr on pr.id = s.owner_id
      where s.project_id = p_project and public.ist_date(s.created_at) <= p_date
        and (public.ist_date(s.created_at) = p_date or s.status <> 'closed')), '[]'::jsonb),
    'tomorrow', coalesce((
      select jsonb_agg(jsonb_build_object('name', coalesce(w.name, c.name, p.chowk_trade || ' × ' || p.chowk_count),
                                          'kind', case when w.id is not null then 'worker' when c.id is not null then 'contractor' else 'chowk' end)
                       order by coalesce(w.name, c.name, p.chowk_trade))
      from public.work_plans p left join public.workers w on w.id = p.worker_id left join public.contractors c on c.id = p.contractor_id
      where p.project_id = p_project and p.date = p_date + 1), '[]'::jsonb),
    'transport', coalesce((
      select jsonb_agg(jsonb_build_object('number', t.number, 'title', t.title, 'kind', t.kind, 'status', t.status) order by t.number)
      from public.transport_requests t where t.project_id = p_project and t.needed_on = p_date), '[]'::jsonb))
$$;

create or replace function public.get_dpr(p_project uuid, p_date date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  d public.dprs;
begin
  if p_date is null or not public.can_view_project(p_project) then
    raise exception 'not_authorized';
  end if;
  select * into d from public.dprs where project_id = p_project and date = p_date;
  return jsonb_build_object(
    'id', d.id, 'project_id', p_project, 'date', p_date, 'status', coalesce(d.status, 'draft'),
    'manpower_note', d.manpower_note, 'hindrances', d.hindrances, 'safety', d.safety, 'tomorrow_note', d.tomorrow_note,
    'weather', d.weather, 'shared_with_client', coalesce(d.shared_with_client, false),
    'submitted_by_name', (select full_name from public.profiles where id = d.submitted_by), 'submitted_at', d.submitted_at,
    'sections', case when d.status = 'submitted' then d.snapshot else public.dpr_sections(p_project, p_date) end);
end;
$$;

-- Rights and the date for writing a project-day's DPR. Internal.
create or replace function public.assert_dpr_writer(p_project uuid, p_date date)
returns uuid language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
begin
  if v_firm is null or not public.can_view_project(p_project) or not public.has_permission(v_firm, 'dpr.submit') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if p_date is null or p_date > public.ist_date(now()) then
    raise exception 'invalid_dates';
  end if;
  return v_firm;
end;
$$;

-- p keys: manpower_note, hindrances, safety, tomorrow_note, weather. Keys left out keep their value.
create or replace function public.save_dpr(p_project uuid, p_date date, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_dpr_writer(p_project, p_date);
  v jsonb := coalesce(p, '{}');
  d public.dprs;
begin
  insert into public.dprs (firm_id, project_id, date, updated_by) values (v_firm, p_project, p_date, auth.uid())
  on conflict (project_id, date) do nothing;
  select * into d from public.dprs where project_id = p_project and date = p_date for update;
  if d.status = 'submitted' then
    raise exception 'already_submitted';
  end if;
  update public.dprs set
    manpower_note = case when v ? 'manpower_note' then nullif(trim(coalesce(v ->> 'manpower_note', '')), '') else manpower_note end,
    hindrances = case when v ? 'hindrances' then nullif(trim(coalesce(v ->> 'hindrances', '')), '') else hindrances end,
    safety = case when v ? 'safety' then nullif(trim(coalesce(v ->> 'safety', '')), '') else safety end,
    tomorrow_note = case when v ? 'tomorrow_note' then nullif(trim(coalesce(v ->> 'tomorrow_note', '')), '') else tomorrow_note end,
    weather = case when v ? 'weather' then nullif(trim(coalesce(v ->> 'weather', '')), '') else weather end,
    updated_by = auth.uid(), updated_at = now()
  where id = d.id;
  return d.id;
end;
$$;

create or replace function public.submit_dpr(p_project uuid, p_date date)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_dpr_writer(p_project, p_date);
  d public.dprs;
begin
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

create or replace function public.reopen_dpr(p_dpr uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  d public.dprs;
begin
  select * into d from public.dprs where id = p_dpr for update;
  if d.id is null or not public.can_view_project(d.project_id) or not public.has_permission(d.firm_id, 'approvals.approve') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(d.firm_id, false);
  if d.status <> 'submitted' then
    raise exception 'invalid_state';
  end if;
  update public.dprs set status = 'draft', snapshot = null, shared_with_client = false, updated_by = auth.uid(), updated_at = now()
  where id = d.id;
end;
$$;

create or replace function public.share_dpr(p_dpr uuid, p_share boolean)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  d public.dprs;
begin
  select * into d from public.dprs where id = p_dpr for update;
  if d.id is null or not public.can_view_project(d.project_id) or not public.has_permission(d.firm_id, 'approvals.approve') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(d.firm_id, false);
  if d.status <> 'submitted' or p_share is null then
    raise exception 'invalid_state';
  end if;
  update public.dprs set shared_with_client = p_share, updated_at = now() where id = d.id;
end;
$$;

-- Material used on site that day: a consumption movement dated at noon IST of p_date.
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
  if exists (select 1 from public.dprs where project_id = p_project and date = p_date and status = 'submitted') then
    raise exception 'already_submitted';
  end if;
  perform 1 from public.projects where id = p_project for no key update;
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

create or replace function public.delete_material_use(p_movement uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  m public.stock_movements;
begin
  select * into m from public.stock_movements where id = p_movement;
  if m.id is null or m.kind <> 'consumption' or m.project_id is null then
    raise exception 'invalid_input';
  end if;
  perform public.assert_dpr_writer(m.project_id, public.ist_date(m.created_at));
  if exists (select 1 from public.dprs where project_id = m.project_id and date = public.ist_date(m.created_at) and status = 'submitted') then
    raise exception 'already_submitted';
  end if;
  delete from public.stock_movements where id = m.id;
end;
$$;

-- DPRs of a project in a date range, newest first, with manpower counts.
create or replace function public.list_dprs(p_project uuid, p_from date, p_to date)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_project(p_project) then
    raise exception 'not_authorized';
  end if;
  return query
  select jsonb_build_object('id', d.id, 'date', d.date, 'status', d.status, 'shared_with_client', d.shared_with_client,
    'planned', (coalesce(d.snapshot, public.dpr_sections(d.project_id, d.date)) -> 'manpower' ->> 'planned')::int,
    'present', (coalesce(d.snapshot, public.dpr_sections(d.project_id, d.date)) -> 'manpower' ->> 'present')::int)
  from public.dprs d
  where d.project_id = p_project and d.date between p_from and p_to
  order by d.date desc;
end;
$$;

grant execute on function public.get_dpr(uuid, date) to authenticated;
grant execute on function public.save_dpr(uuid, date, jsonb) to authenticated;
grant execute on function public.submit_dpr(uuid, date) to authenticated;
grant execute on function public.reopen_dpr(uuid) to authenticated;
grant execute on function public.share_dpr(uuid, boolean) to authenticated;
grant execute on function public.record_material_use(uuid, date, uuid, numeric, text) to authenticated;
grant execute on function public.delete_material_use(uuid) to authenticated;
grant execute on function public.list_dprs(uuid, date, date) to authenticated;
