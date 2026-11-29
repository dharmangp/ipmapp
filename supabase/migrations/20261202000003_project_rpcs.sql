-- Project lifecycle: create from template (with scheduling), update, status, members, active-project
-- limit, progress roll-up, health, list and detail.

-- ---------- Limit ----------

create or replace function public.active_project_count(p_firm_id uuid)
returns int language sql stable security definer set search_path = ''
as $$
  select count(*)::int from public.projects
  where firm_id = p_firm_id and status in ('planning', 'active', 'on_hold');
$$;

-- Null means unlimited (free-forever firms). Trials use their plan (starter by default).
create or replace function public.active_project_limit(p_firm_id uuid)
returns int language sql stable security definer set search_path = ''
as $$
  select case when f.status = 'free_forever' then null else p.active_project_limit + f.extra_projects end
  from public.firms f join public.plans p on p.id = f.plan_id
  where f.id = p_firm_id;
$$;

create or replace function public.assert_project_slot(p_firm_id uuid)
returns void language plpgsql stable security definer set search_path = ''
as $$
declare
  v_limit int := public.active_project_limit(p_firm_id);
begin
  if v_limit is not null and public.active_project_count(p_firm_id) >= v_limit then
    raise exception 'project_limit_reached';
  end if;
end;
$$;

-- ---------- Details validation ----------

-- Validates and normalises the editable project fields. Raises invalid_input / invalid_dates / invalid_phone.
create or replace function public.normalized_project_details(p jsonb)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_start date;
  v_target date;
  v_lat numeric;
  v_lng numeric;
  v_geofence int;
  v_area numeric;
  v_budget bigint;
  v_type text := coalesce(nullif(p ->> 'type', ''), 'residential');
  v_phone text;
  v_email text := nullif(lower(trim(coalesce(p ->> 'client_email', ''))), '');
begin
  begin
    v_start := nullif(p ->> 'start_date', '')::date;
    v_target := nullif(p ->> 'target_date', '')::date;
    v_lat := nullif(p ->> 'lat', '')::numeric;
    v_lng := nullif(p ->> 'lng', '')::numeric;
    v_geofence := coalesce(nullif(p ->> 'geofence_m', '')::int, 70);
    v_area := nullif(p ->> 'area_sqft', '')::numeric;
    v_budget := nullif(p ->> 'budget_paise', '')::bigint;
  exception when data_exception then
    raise exception 'invalid_input';
  end;

  if v_start is null then
    raise exception 'invalid_input';
  end if;
  if v_target is not null and v_target < v_start then
    raise exception 'invalid_dates';
  end if;
  if (v_lat is not null and v_lat not between -90 and 90) or (v_lng is not null and v_lng not between -180 and 180)
     or ((v_lat is null) <> (v_lng is null))
     or v_geofence not between 20 and 1000
     or (v_area is not null and v_area <= 0)
     or (v_budget is not null and v_budget < 0)
     or v_type not in (select unnest(enum_range(null::public.project_type))::text)
     or (v_email is not null and v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then
    raise exception 'invalid_input';
  end if;
  if nullif(trim(coalesce(p ->> 'client_phone', '')), '') is not null then
    v_phone := public.normalize_in_phone(p ->> 'client_phone');
  end if;

  return jsonb_build_object(
    'client_name', nullif(trim(coalesce(p ->> 'client_name', '')), ''),
    'client_phone', v_phone,
    'client_email', v_email,
    'site_address', nullif(trim(coalesce(p ->> 'site_address', '')), ''),
    'lat', v_lat, 'lng', v_lng, 'geofence_m', v_geofence,
    'type', v_type, 'area_sqft', v_area, 'budget_paise', v_budget,
    'start_date', v_start, 'target_date', v_target);
end;
$$;

-- ---------- Scheduling ----------

-- Lays out every activity from the project start, in (phase, position) order:
-- start = max(project start, latest end of non-skipped dependencies + 1); end = start + days - 1.
create or replace function public.schedule_project(p_project_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project_start date;
  v_ends jsonb := '{}';
  v_dep_end date;
  v_start date;
  a record;
begin
  select start_date into v_project_start from public.projects where id = p_project_id;
  for a in
    select act.id, act.default_days
    from public.activities act
    join public.project_phases ph on ph.id = act.phase_id
    where act.project_id = p_project_id
    order by ph.position, act.position
  loop
    select max((v_ends ->> d.depends_on_id::text)::date) into v_dep_end
    from public.activity_dependencies d
    join public.activities dep on dep.id = d.depends_on_id
    where d.activity_id = a.id and dep.status <> 'skipped';

    v_start := greatest(v_project_start, coalesce(v_dep_end + 1, v_project_start));
    update public.activities
    set planned_start = v_start, planned_end = v_start + a.default_days - 1, updated_at = now()
    where id = a.id;
    v_ends := v_ends || jsonb_build_object(a.id::text, v_start + a.default_days - 1);
  end loop;
end;
$$;

-- ---------- Create / update ----------

create or replace function public.create_project(p_firm_id uuid, p_name text, p_details jsonb, p_template_id uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  d jsonb;
  v_name text := trim(coalesce(p_name, ''));
  v_template uuid;
  v_project uuid;
  v_phase uuid;
  v_act uuid;
  v_phases jsonb := '{}';
  v_acts jsonb := '{}';
  v_start date;
  r record;
begin
  if not public.has_permission(p_firm_id, 'projects.create') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;
  d := public.normalized_project_details(coalesce(p_details, '{}'));
  perform public.assert_project_slot(p_firm_id);

  if p_template_id is null then
    select id into v_template from public.project_templates where firm_id = p_firm_id and is_default;
  else
    select id into v_template from public.project_templates where id = p_template_id and firm_id = p_firm_id;
  end if;
  if v_template is null then
    raise exception 'invalid_input';
  end if;

  v_start := (d ->> 'start_date')::date;
  insert into public.projects (firm_id, name, client_name, client_phone, client_email, site_address, lat, lng,
                               geofence_m, type, area_sqft, budget_paise, start_date, target_date, created_by)
  values (p_firm_id, v_name, d ->> 'client_name', d ->> 'client_phone', d ->> 'client_email', d ->> 'site_address',
          (d ->> 'lat')::numeric, (d ->> 'lng')::numeric, (d ->> 'geofence_m')::int, (d ->> 'type')::public.project_type,
          (d ->> 'area_sqft')::numeric, (d ->> 'budget_paise')::bigint, v_start, (d ->> 'target_date')::date, auth.uid())
  returning id into v_project;

  for r in
    select phase_no, min(phase_name) as phase_name
    from public.template_activities where template_id = v_template
    group by phase_no order by phase_no
  loop
    insert into public.project_phases (firm_id, project_id, position, name)
    values (p_firm_id, v_project, r.phase_no, r.phase_name)
    returning id into v_phase;
    v_phases := v_phases || jsonb_build_object(r.phase_no::text, v_phase);
  end loop;

  for r in select * from public.template_activities where template_id = v_template order by position loop
    insert into public.activities (firm_id, project_id, phase_id, code, name, position, kind, optional, default_days,
                                   planned_start, planned_end)
    values (p_firm_id, v_project, (v_phases ->> r.phase_no::text)::uuid, r.code, r.name, r.position, r.kind, r.optional,
            r.default_days, v_start, v_start + r.default_days - 1)
    returning id into v_act;
    v_acts := v_acts || jsonb_build_object(r.code, v_act);
  end loop;

  insert into public.activity_dependencies (activity_id, depends_on_id, firm_id, project_id)
  select distinct (v_acts ->> t.code)::uuid, (v_acts ->> dc.code)::uuid, p_firm_id, v_project
  from public.template_activities t
  cross join lateral unnest(t.depends_on_codes) as dc(code)
  where t.template_id = v_template and v_acts ? dc.code and dc.code <> t.code;

  perform public.schedule_project(v_project);

  insert into public.project_members (project_id, firm_id, user_id) values (v_project, p_firm_id, auth.uid());
  return v_project;
end;
$$;

create or replace function public.update_project(p_project_id uuid, p_name text, p_details jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_name text := trim(coalesce(p_name, ''));
  d jsonb;
begin
  if v_firm is null or not public.can_manage_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;
  d := public.normalized_project_details(coalesce(p_details, '{}'));
  update public.projects set
    name = v_name, client_name = d ->> 'client_name', client_phone = d ->> 'client_phone',
    client_email = d ->> 'client_email', site_address = d ->> 'site_address',
    lat = (d ->> 'lat')::numeric, lng = (d ->> 'lng')::numeric, geofence_m = (d ->> 'geofence_m')::int,
    type = (d ->> 'type')::public.project_type, area_sqft = (d ->> 'area_sqft')::numeric,
    budget_paise = (d ->> 'budget_paise')::bigint, start_date = (d ->> 'start_date')::date,
    target_date = (d ->> 'target_date')::date
  where id = p_project_id;
end;
$$;

create or replace function public.set_project_status(p_project_id uuid, p_status public.project_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_old public.project_status;
begin
  if v_firm is null or not public.can_manage_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  perform 1 from public.firms where id = v_firm for update; -- serialise limit checks per firm
  select status into v_old from public.projects where id = p_project_id;
  if p_status in ('planning', 'active', 'on_hold') and v_old in ('completed', 'archived') then
    perform public.assert_project_slot(v_firm);
  end if;
  update public.projects set status = p_status where id = p_project_id;
end;
$$;

create or replace function public.set_project_members(p_project_id uuid, p_user_ids uuid[])
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_ids uuid[] := array(select distinct x from unnest(coalesce(p_user_ids, '{}') || auth.uid()) x where x is not null);
begin
  if v_firm is null or not public.can_manage_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if exists (
    select 1 from unnest(v_ids) u(id)
    where not exists (select 1 from public.firm_memberships m
                      where m.firm_id = v_firm and m.user_id = u.id and m.status = 'active')
  ) then
    raise exception 'invalid_input';
  end if;
  delete from public.project_members where project_id = p_project_id and user_id <> all (v_ids);
  insert into public.project_members (project_id, firm_id, user_id)
  select p_project_id, v_firm, u.id from unnest(v_ids) u(id)
  on conflict (project_id, user_id) do nothing;
end;
$$;

-- ---------- Progress and health ----------

-- Duration-weighted % complete over non-skipped top-level activities; 0 when nothing counts.
create or replace function public.project_progress(p_project_id uuid)
returns int language sql stable security definer set search_path = ''
as $$
  select coalesce(round(
    sum((planned_end - planned_start + 1) * case when status = 'done' then 100 else progress_pct end)::numeric
    / nullif(sum(planned_end - planned_start + 1), 0))::int, 0)
  from public.activities
  where project_id = p_project_id and parent_id is null and status <> 'skipped';
$$;

-- red: target passed (not completed) or finish > target + 7; amber: overdue activities or finish > target.
create or replace function public.project_health(p_project_id uuid, p_today date default current_date)
returns text language plpgsql stable security definer set search_path = ''
as $$
declare
  v_target date;
  v_status public.project_status;
  v_overdue int;
  v_finish date;
begin
  select target_date, status into v_target, v_status from public.projects where id = p_project_id;
  if v_status = 'completed' then
    return 'green';
  end if;
  select count(*) filter (where status <> 'done' and planned_end < p_today), max(planned_end)
  into v_overdue, v_finish
  from public.activities
  where project_id = p_project_id and parent_id is null and status <> 'skipped';

  if v_target is not null and (v_target < p_today or v_finish > v_target + 7) then
    return 'red';
  elsif v_overdue > 0 or (v_target is not null and v_finish > v_target) then
    return 'amber';
  end if;
  return 'green';
end;
$$;

-- ---------- Reads ----------

create or replace function public.list_projects(p_firm_id uuid)
returns table (id uuid, name text, status public.project_status, type public.project_type, client_name text,
               start_date date, target_date date, pct_complete int, health text, open_issues int, open_snags int)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.name, p.status, p.type, p.client_name, p.start_date, p.target_date,
         public.project_progress(p.id), public.project_health(p.id),
         (select count(*)::int from public.issues i where i.project_id = p.id and i.status <> 'closed'),
         (select count(*)::int from public.snags s where s.project_id = p.id and s.status = 'open')
  from public.projects p
  where p.firm_id = p_firm_id and public.can_view_project(p.id)
  order by (p.status in ('planning', 'active', 'on_hold')) desc, lower(p.name);
$$;

create or replace function public.get_project(p_project_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v jsonb;
begin
  if not public.can_view_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  select to_jsonb(p) || jsonb_build_object(
      'pct_complete', public.project_progress(p.id),
      'health', public.project_health(p.id),
      'can_manage', public.can_manage_project(p.id),
      'members', coalesce((
        select jsonb_agg(jsonb_build_object('user_id', pm.user_id, 'full_name', pr.full_name, 'email', pr.email,
                                            'phone', pr.phone, 'roles', fm.roles) order by lower(coalesce(pr.full_name, pr.email, '')))
        from public.project_members pm
        left join public.profiles pr on pr.id = pm.user_id
        left join public.firm_memberships fm on fm.firm_id = pm.firm_id and fm.user_id = pm.user_id
        where pm.project_id = p.id), '[]'),
      'phases', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', ph.id, 'name', ph.name, 'position', ph.position,
          'activities', coalesce((
            select jsonb_agg(to_jsonb(a) || jsonb_build_object('depends_on', coalesce((
                select jsonb_agg(d.depends_on_id) from public.activity_dependencies d where d.activity_id = a.id), '[]'))
              order by coalesce(pa.position, a.position), a.parent_id nulls first, a.position)
            from public.activities a
            left join public.activities pa on pa.id = a.parent_id
            where a.phase_id = ph.id), '[]')) order by ph.position)
        from public.project_phases ph where ph.project_id = p.id), '[]'))
  into v
  from public.projects p where p.id = p_project_id;
  return v;
end;
$$;

grant execute on function public.create_project(uuid, text, jsonb, uuid) to authenticated;
grant execute on function public.update_project(uuid, text, jsonb) to authenticated;
grant execute on function public.set_project_status(uuid, public.project_status) to authenticated;
grant execute on function public.set_project_members(uuid, uuid[]) to authenticated;
grant execute on function public.list_projects(uuid) to authenticated;
grant execute on function public.get_project(uuid) to authenticated;
