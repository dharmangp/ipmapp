-- Plan editing: phases, activities (incl. sub-tasks), dependencies without loops, cascade rescheduling,
-- and the progress log.

-- Returns null instead of raising when the text is not a uuid.
create or replace function public.try_uuid(p text)
returns uuid language plpgsql immutable set search_path = ''
as $$
begin
  return p::uuid;
exception when others then
  return null;
end;
$$;

create or replace function public.assert_can_manage(p_project_id uuid)
returns uuid language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
begin
  if v_firm is null or not public.can_manage_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  return v_firm;
end;
$$;

create or replace function public.add_phase(p_project_id uuid, p_name text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_can_manage(p_project_id);
  v_id uuid;
begin
  if char_length(trim(coalesce(p_name, ''))) not between 1 and 120 then
    raise exception 'invalid_input';
  end if;
  insert into public.project_phases (firm_id, project_id, position, name)
  values (v_firm, p_project_id,
          coalesce((select max(position) from public.project_phases where project_id = p_project_id), 0) + 1, trim(p_name))
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.rename_phase(p_phase_id uuid, p_name text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.project_phases where id = p_phase_id);
begin
  perform public.assert_can_manage(v_project);
  if char_length(trim(coalesce(p_name, ''))) not between 1 and 120 then
    raise exception 'invalid_input';
  end if;
  update public.project_phases set name = trim(p_name) where id = p_phase_id;
end;
$$;

create or replace function public.add_activity(p_phase_id uuid, p_name text, p_days int default 1, p_parent_id uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.project_phases where id = p_phase_id);
  v_firm uuid := public.assert_can_manage(v_project);
  v_code text;
  v_pos int;
  v_start date;
  v_parent public.activities;
  v_id uuid;
begin
  if char_length(trim(coalesce(p_name, ''))) not between 1 and 200 or coalesce(p_days, 0) < 1 then
    raise exception 'invalid_input';
  end if;
  select (coalesce(max(code::int) filter (where code ~ '^\d+$'), 0) + 1)::text into v_code
  from public.activities where project_id = v_project;

  if p_parent_id is not null then
    select * into v_parent from public.activities where id = p_parent_id and phase_id = p_phase_id;
    if v_parent.id is null then
      raise exception 'invalid_input';
    end if;
    v_pos := coalesce((select max(position) from public.activities where parent_id = p_parent_id), 0) + 1;
    v_start := v_parent.planned_start;
  else
    v_pos := coalesce((select max(position) from public.activities where phase_id = p_phase_id and parent_id is null), 0) + 1;
    v_start := coalesce((select max(planned_end) + 1 from public.activities where phase_id = p_phase_id),
                        (select start_date from public.projects where id = v_project));
  end if;

  insert into public.activities (firm_id, project_id, phase_id, parent_id, code, name, position, default_days,
                                 planned_start, planned_end)
  values (v_firm, v_project, p_phase_id, p_parent_id, v_code, trim(p_name), v_pos, p_days, v_start, v_start + p_days - 1)
  returning id into v_id;
  return v_id;
end;
$$;

-- Allowed keys: name, rooms, owner_id, notes, optional.
create or replace function public.update_activity(p_activity_id uuid, p_patch jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.activities where id = p_activity_id);
  v_owner uuid;
begin
  perform public.assert_can_manage(v_project);
  if exists (select 1 from jsonb_object_keys(coalesce(p_patch, '{}')) k
             where k not in ('name', 'rooms', 'owner_id', 'notes', 'optional')) then
    raise exception 'invalid_input';
  end if;
  if p_patch ? 'name' and char_length(trim(coalesce(p_patch ->> 'name', ''))) not between 1 and 200 then
    raise exception 'invalid_input';
  end if;
  if p_patch ? 'owner_id' and p_patch ->> 'owner_id' is not null then
    v_owner := public.try_uuid(p_patch ->> 'owner_id');
    if v_owner is null or not exists (select 1 from public.project_members
                                      where project_id = v_project and user_id = v_owner) then
      raise exception 'invalid_input';
    end if;
  end if;
  if p_patch ? 'rooms' and jsonb_typeof(p_patch -> 'rooms') <> 'array' then
    raise exception 'invalid_input';
  end if;

  update public.activities set
    name = case when p_patch ? 'name' then trim(p_patch ->> 'name') else name end,
    rooms = case when p_patch ? 'rooms'
                 then array(select trim(x) from jsonb_array_elements_text(p_patch -> 'rooms') x where trim(x) <> '')
                 else rooms end,
    owner_id = case when p_patch ? 'owner_id' then v_owner else owner_id end,
    notes = case when p_patch ? 'notes' then nullif(trim(coalesce(p_patch ->> 'notes', '')), '') else notes end,
    optional = case when p_patch ? 'optional' then (p_patch ->> 'optional')::boolean else optional end,
    updated_at = now()
  where id = p_activity_id;
end;
$$;

create or replace function public.delete_activity(p_activity_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.activities where id = p_activity_id);
begin
  perform public.assert_can_manage(v_project);
  if (select kind from public.activities where id = p_activity_id) <> 'standard' then
    raise exception 'invalid_input';
  end if;
  delete from public.activities where id = p_activity_id;
end;
$$;

create or replace function public.reorder_activities(p_phase_id uuid, p_activity_ids uuid[])
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.project_phases where id = p_phase_id);
begin
  perform public.assert_can_manage(v_project);
  if (select array_agg(id order by id) from public.activities where phase_id = p_phase_id and parent_id is null)
     is distinct from (select array_agg(x order by x) from unnest(p_activity_ids) x) then
    raise exception 'invalid_input';
  end if;
  update public.activities a set position = o.ord, updated_at = now()
  from unnest(p_activity_ids) with ordinality as o(id, ord)
  where a.id = o.id;
end;
$$;

-- Replaces an activity's dependencies. Refuses loops (including waiting on itself).
create or replace function public.set_activity_dependencies(p_activity_id uuid, p_depends_on uuid[])
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.activities where id = p_activity_id);
  v_firm uuid := public.assert_can_manage(v_project);
  v_deps uuid[] := array(select distinct x from unnest(coalesce(p_depends_on, '{}')) x where x is not null);
begin
  if p_activity_id = any (v_deps) then
    raise exception 'dependency_cycle';
  end if;
  if exists (select 1 from unnest(v_deps) d(id)
             where not exists (select 1 from public.activities a where a.id = d.id and a.project_id = v_project)) then
    raise exception 'invalid_input';
  end if;
  -- Walk "depends on" edges from the new dependencies (ignoring this activity's current edges, which are
  -- being replaced). Reaching this activity means a loop. UNION stops on revisits, so this always ends.
  if exists (
    with recursive walk(id) as (
      select unnest(v_deps)
      union
      select d.depends_on_id from public.activity_dependencies d join walk w on d.activity_id = w.id
      where d.activity_id <> p_activity_id
    )
    select 1 from walk where id = p_activity_id
  ) then
    raise exception 'dependency_cycle';
  end if;

  delete from public.activity_dependencies where activity_id = p_activity_id;
  insert into public.activity_dependencies (activity_id, depends_on_id, firm_id, project_id)
  select p_activity_id, d, v_firm, v_project from unnest(v_deps) d;
end;
$$;

-- Moves one activity, then pushes later every activity that (transitively) depends on it and would now
-- start on or before a predecessor's end. Durations are kept. Returns how many activities moved.
create or replace function public.reschedule_activity(p_activity_id uuid, p_start date, p_end date)
returns int language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.activities where id = p_activity_id);
  v_project_start date;
  v_descendants uuid[];
  v_moved uuid[] := array[p_activity_id];
  v_pass int := 0;
  v_max_pass int;
  v_changed uuid[];
begin
  perform public.assert_can_manage(v_project);
  select start_date into v_project_start from public.projects where id = v_project;
  if p_start is null or p_end is null or p_end < p_start or p_start < v_project_start then
    raise exception 'invalid_dates';
  end if;

  update public.activities set planned_start = p_start, planned_end = p_end, updated_at = now()
  where id = p_activity_id;

  v_descendants := array(
    with recursive down(id) as (
      select d.activity_id from public.activity_dependencies d where d.depends_on_id = p_activity_id
      union
      select d.activity_id from public.activity_dependencies d join down on d.depends_on_id = down.id
    )
    select id from down where id <> p_activity_id);
  v_max_pass := cardinality(v_descendants) + 1;

  loop
    v_pass := v_pass + 1;
    with need as (
      select d.activity_id, max(p.planned_end) + 1 as new_start
      from public.activity_dependencies d
      join public.activities p on p.id = d.depends_on_id
      where d.activity_id = any (v_descendants) and p.status <> 'skipped'
      group by d.activity_id
    ), upd as (
      update public.activities s
      set planned_end = need.new_start + (s.planned_end - s.planned_start),
          planned_start = need.new_start,
          updated_at = now()
      from need
      where s.id = need.activity_id and s.planned_start < need.new_start
      returning s.id
    )
    select array_agg(id) into v_changed from upd;
    exit when v_changed is null or v_pass >= v_max_pass;
    v_moved := v_moved || v_changed;
  end loop;

  return (select count(distinct x)::int from unnest(v_moved) x);
end;
$$;

create or replace function public.log_activity_progress(p_activity_id uuid, p_status public.activity_status,
                                                        p_progress_pct int, p_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  a public.activities;
  v_pct int;
  v_id uuid;
begin
  select * into a from public.activities where id = p_activity_id;
  if a.id is null or not public.can_update_activity(p_activity_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(a.firm_id, public.caller_is_free_role(a.firm_id));
  v_pct := coalesce(p_progress_pct, a.progress_pct);
  if p_status is null or v_pct not between 0 and 100 then
    raise exception 'invalid_input';
  end if;
  if p_status = 'skipped' and not (a.optional and public.can_manage_project(a.project_id)) then
    raise exception 'invalid_input';
  end if;
  if a.kind = 'snag_rectification' and p_status = 'done'
     and exists (select 1 from public.snags where project_id = a.project_id and status = 'open') then
    raise exception 'open_snags';
  end if;
  if p_status = 'done' then
    v_pct := 100;
  end if;

  update public.activities set
    status = p_status,
    progress_pct = v_pct,
    actual_start = case when p_status in ('in_progress', 'done') then coalesce(actual_start, current_date) else actual_start end,
    actual_end = case when p_status = 'done' then current_date else null end,
    updated_at = now()
  where id = p_activity_id;

  insert into public.activity_updates (firm_id, project_id, activity_id, author_id, status, progress_pct, note)
  values (a.firm_id, a.project_id, p_activity_id, auth.uid(), p_status, v_pct, nullif(trim(coalesce(p_note, '')), ''))
  returning id into v_id;
  return v_id;
end;
$$;

grant execute on function public.add_phase(uuid, text) to authenticated;
grant execute on function public.rename_phase(uuid, text) to authenticated;
grant execute on function public.add_activity(uuid, text, int, uuid) to authenticated;
grant execute on function public.update_activity(uuid, jsonb) to authenticated;
grant execute on function public.delete_activity(uuid) to authenticated;
grant execute on function public.reorder_activities(uuid, uuid[]) to authenticated;
grant execute on function public.set_activity_dependencies(uuid, uuid[]) to authenticated;
grant execute on function public.reschedule_activity(uuid, date, date) to authenticated;
grant execute on function public.log_activity_progress(uuid, public.activity_status, int, text) to authenticated;
