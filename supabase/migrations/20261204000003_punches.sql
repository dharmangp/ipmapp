-- Punches (idempotent by client id), crew marking, contractor headcount, attendance-day derivation and
-- missed punch-outs. Attendance dates are IST.

create or replace function public.ist_date(p_at timestamptz)
returns date language sql immutable set search_path = ''
as $$ select (p_at at time zone 'Asia/Kolkata')::date $$;

create or replace function public.distance_m(p_lat1 numeric, p_lng1 numeric, p_lat2 numeric, p_lng2 numeric)
returns int language sql immutable set search_path = ''
as $$
  select round(2 * 6371000 * asin(sqrt(
    power(sin(radians(p_lat2 - p_lat1) / 2), 2)
    + cos(radians(p_lat1)) * cos(radians(p_lat2)) * power(sin(radians(p_lng2 - p_lng1) / 2), 2))))::int;
$$;

-- The person's latest punch at or before p_at within 12 h, if it is an "in" (an open shift).
create or replace function public.open_punch_in(p_worker uuid, p_contractor uuid, p_at timestamptz)
returns public.punches language sql stable security definer set search_path = ''
as $$
  select p.* from (
    select * from public.punches
    where (worker_id = p_worker or contractor_id = p_contractor) and at <= p_at and at > p_at - interval '12 hours'
    order by at desc limit 1) p
  where p.kind = 'in';
$$;

-- Sets the day from punches unless the office set it: in + later out → present. Internal.
create or replace function public.derive_day(p_worker uuid, p_contractor uuid, p_date date)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_in public.punches;
begin
  if exists (select 1 from public.attendance_days
             where worker_id is not distinct from p_worker and contractor_id is not distinct from p_contractor
               and date = p_date and set_by_office) then
    return;
  end if;
  select * into v_in from public.punches
  where (worker_id = p_worker or contractor_id = p_contractor) and kind = 'in' and public.ist_date(at) = p_date
  order by at limit 1;
  if v_in.id is null then
    return;
  end if;
  if exists (select 1 from public.punches o
             where (o.worker_id = p_worker or o.contractor_id = p_contractor) and o.kind = 'out' and o.at > v_in.at
               and o.at <= v_in.at + interval '12 hours') then
    insert into public.attendance_days (firm_id, worker_id, contractor_id, project_id, date, day_type, updated_at)
    values (v_in.firm_id, p_worker, p_contractor, v_in.project_id, p_date, 'present', now())
    on conflict (worker_id, contractor_id, date) do update
      set day_type = 'present', project_id = excluded.project_id, updated_at = now();
  end if;
end;
$$;

-- p_punch keys: id, firm_id, project_id, kind, at, lat?, lng?, accuracy_m?, photo_paths, headcount?.
create or replace function public.record_punch(p_punch jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_punch, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_firm uuid := public.try_uuid(v ->> 'firm_id');
  v_project public.projects;
  v_kind public.punch_kind;
  v_at timestamptz;
  v_lat numeric;
  v_lng numeric;
  v_acc numeric;
  v_head int;
  v_photos text[];
  v_worker uuid;
  v_contractor uuid;
  v_existing public.punches;
  v_open public.punches;
  v_dist int;
  v_date date;
begin
  if v_id is null or v_firm is null then
    raise exception 'invalid_input';
  end if;
  select * into v_existing from public.punches where id = v_id;
  if v_existing.id is not null then
    if v_existing.created_by is distinct from auth.uid() then
      raise exception 'not_authorized';
    end if;
    return v_existing.id; -- already synced
  end if;

  begin
    v_kind := (v ->> 'kind')::public.punch_kind;
    v_at := (v ->> 'at')::timestamptz;
    v_lat := nullif(v ->> 'lat', '')::numeric;
    v_lng := nullif(v ->> 'lng', '')::numeric;
    v_acc := nullif(v ->> 'accuracy_m', '')::numeric;
    v_head := nullif(v ->> 'headcount', '')::int;
    v_photos := coalesce((select array_agg(x) from jsonb_array_elements_text(v -> 'photo_paths') x), '{}');
  exception when others then
    raise exception 'invalid_input';
  end;
  select * into v_project from public.projects where id = public.try_uuid(v ->> 'project_id') and firm_id = v_firm;
  v_worker := public.my_worker_id(v_firm);
  v_contractor := public.my_contractor_id(v_firm);
  if v_contractor is not null and (v_worker is null or v_head is not null) then
    v_worker := null;
  else
    v_contractor := null;
  end if;
  if v_project.id is null or num_nonnulls(v_worker, v_contractor) = 0 then
    raise exception 'not_authorized';
  end if;
  v_date := public.ist_date(v_at);
  if not exists (select 1 from public.project_members where project_id = v_project.id and user_id = auth.uid())
     and not exists (select 1 from public.work_plans where project_id = v_project.id and date = v_date
                     and (worker_id = v_worker or contractor_id = v_contractor)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, true);

  if v_kind is null or v_at is null or cardinality(v_photos) = 0 or (v_lat is null) <> (v_lng is null)
     or (v_contractor is not null and v_kind = 'in' and coalesce(v_head, 0) < 1) then
    raise exception 'invalid_input';
  end if;
  if v_at > now() + interval '10 minutes' or v_at < now() - interval '7 days' then
    raise exception 'invalid_time';
  end if;

  -- One punch at a time per person.
  if v_worker is not null then
    perform 1 from public.workers where id = v_worker for no key update;
  else
    perform 1 from public.contractors where id = v_contractor for no key update;
  end if;
  v_open := public.open_punch_in(v_worker, v_contractor, v_at);
  if v_kind = 'in' and v_open.id is not null then
    raise exception 'already_punched_in';
  elsif v_kind = 'out' and v_open.id is null then
    raise exception 'not_punched_in';
  end if;

  if v_lat is not null and v_project.lat is not null then
    v_dist := public.distance_m(v_project.lat, v_project.lng, v_lat, v_lng);
  end if;
  insert into public.punches (id, firm_id, worker_id, contractor_id, project_id, kind, at, lat, lng, accuracy_m, distance_m,
                              off_site, no_fix, wrong_site, headcount, photo_paths, created_by)
  values (v_id, v_firm, v_worker, v_contractor, v_project.id, v_kind, v_at, v_lat, v_lng, v_acc, v_dist,
          coalesce(v_dist > v_project.geofence_m, false), v_lat is null,
          exists (select 1 from public.work_plans w where w.date = v_date and (w.worker_id = v_worker or w.contractor_id = v_contractor))
            and not exists (select 1 from public.work_plans w where w.date = v_date and w.project_id = v_project.id
                            and (w.worker_id = v_worker or w.contractor_id = v_contractor)),
          case when v_kind = 'in' then v_head end, v_photos, auth.uid());

  perform public.derive_day(v_worker, v_contractor, public.ist_date(coalesce(v_open.at, v_at)));
  return v_id;
end;
$$;

-- Marks a crew without phones: one "in" per worker with the group photo, and an office-set day.
create or replace function public.mark_crew_attendance(p_project uuid, p_worker_ids uuid[], p_date date,
                                                       p_day_type public.attendance_day_type, p_photo_path text,
                                                       p_lat numeric, p_lng numeric)
returns int language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  v_project public.projects;
  w uuid;
  v_at timestamptz;
  n int := 0;
begin
  if v_firm is null or not public.can_view_project(p_project) or not public.has_permission(v_firm, 'attendance.mark') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  select * into v_project from public.projects where id = p_project;
  if p_date is null or p_day_type is null or char_length(trim(coalesce(p_photo_path, ''))) = 0
     or coalesce(cardinality(p_worker_ids), 0) = 0
     or (select count(*) from public.workers where id = any (p_worker_ids) and firm_id = v_firm and active)
        <> (select count(distinct x) from unnest(p_worker_ids) x) then
    raise exception 'invalid_input';
  end if;
  v_at := case when p_date = public.ist_date(now()) then now()
               else (p_date + time '09:00') at time zone 'Asia/Kolkata' end;
  foreach w in array (select array_agg(distinct x) from unnest(p_worker_ids) x) loop
    insert into public.punches (id, firm_id, worker_id, project_id, kind, at, lat, lng, distance_m, off_site, no_fix,
                                photo_paths, marked_by, created_by)
    values (gen_random_uuid(), v_firm, w, p_project, 'in', v_at, p_lat, p_lng,
            case when p_lat is not null and v_project.lat is not null
                 then public.distance_m(v_project.lat, v_project.lng, p_lat, p_lng) end,
            coalesce(p_lat is not null and v_project.lat is not null
                     and public.distance_m(v_project.lat, v_project.lng, p_lat, p_lng) > v_project.geofence_m, false),
            p_lat is null, array[p_photo_path], auth.uid(), auth.uid());
    insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type, set_by_office, updated_by, updated_at)
    values (v_firm, w, p_project, p_date, p_day_type, true, auth.uid(), now())
    on conflict (worker_id, contractor_id, date) do update
      set day_type = excluded.day_type, project_id = excluded.project_id, set_by_office = true,
          updated_by = auth.uid(), updated_at = now();
    n := n + 1;
  end loop;
  return n;
end;
$$;

create or replace function public.confirm_headcount(p_punch uuid, p_count int)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  p public.punches;
begin
  select * into p from public.punches where id = p_punch for update;
  if p.id is null or not public.can_view_project(p.project_id) or not public.has_permission(p.firm_id, 'attendance.mark') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p.firm_id, false);
  if p.contractor_id is null or p.kind <> 'in' or p_count is null or p_count < 0 then
    raise exception 'invalid_input';
  end if;
  update public.punches set headcount_confirmed = p_count, confirmed_by = auth.uid() where id = p.id;
end;
$$;

-- Closes shifts open for more than 12 h as missed punch-outs (0.5 day until the office confirms). Internal.
create or replace function public.close_missed_punchouts()
returns int language plpgsql security definer set search_path = ''
as $$
declare
  r record;
  n int := 0;
begin
  for r in
    select distinct on (i.worker_id, i.contractor_id, public.ist_date(i.at)) i.*
    from public.punches i
    where i.kind = 'in' and i.at < now() - interval '12 hours' and i.at > now() - interval '30 days'
      and not exists (select 1 from public.punches o
                      where (o.worker_id = i.worker_id or o.contractor_id = i.contractor_id)
                        and o.kind = 'out' and o.at > i.at and o.at <= i.at + interval '12 hours')
      and not exists (select 1 from public.attendance_days d
                      where d.worker_id is not distinct from i.worker_id and d.contractor_id is not distinct from i.contractor_id
                        and d.date = public.ist_date(i.at)
                        and (d.set_by_office or d.day_type in ('missed_punch_out', 'present')))
    order by i.worker_id, i.contractor_id, public.ist_date(i.at), i.at
  loop
    insert into public.attendance_days (firm_id, worker_id, contractor_id, project_id, date, day_type, updated_at)
    values (r.firm_id, r.worker_id, r.contractor_id, r.project_id, public.ist_date(r.at), 'missed_punch_out', now())
    on conflict (worker_id, contractor_id, date) do update set day_type = 'missed_punch_out', updated_at = now();
    n := n + 1;
  end loop;
  return n;
end;
$$;

-- Hourly in production when pg_cron is available; tests call the function directly.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('close-missed-punchouts', '7 * * * *', 'select public.close_missed_punchouts()');
  end if;
exception when others then
  raise notice 'pg_cron not scheduled: %', sqlerrm;
end;
$$;

grant execute on function public.record_punch(jsonb) to authenticated;
grant execute on function public.mark_crew_attendance(uuid, uuid[], date, public.attendance_day_type, text, numeric, numeric) to authenticated;
grant execute on function public.confirm_headcount(uuid, int) to authenticated;
