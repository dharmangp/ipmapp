-- Attendance corrections by office roles (reason required; Absent→Present flagged, admin clears), OT
-- approval, settled-period locks, the site board and the caller's own month.

-- A date on or before the person's latest settlement is locked. Task 6 adds approved salary sheets. Internal.
create or replace function public.is_period_locked(p_worker uuid, p_contractor uuid, p_date date)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.labour_settlements s
                 where s.worker_id is not distinct from p_worker and s.contractor_id is not distinct from p_contractor
                   and s.up_to >= p_date);
$$;

create or replace function public.person_firm(p_worker uuid, p_contractor uuid)
returns uuid language sql stable security definer set search_path = ''
as $$
  select coalesce((select firm_id from public.workers where id = p_worker),
                  (select firm_id from public.contractors where id = p_contractor));
$$;

create or replace function public.correct_attendance(p_worker uuid, p_contractor uuid, p_date date,
                                                     p_day_type public.attendance_day_type, p_reason text,
                                                     p_ot_hours numeric default 0, p_project uuid default null)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.person_firm(p_worker, p_contractor);
  d public.attendance_days;
  v_flag boolean;
begin
  if v_firm is null or num_nonnulls(p_worker, p_contractor) <> 1 or not public.has_permission(v_firm, 'attendance.correct')
     or not public.can_view_person(p_worker, p_contractor) or public.is_person_self(p_worker, p_contractor) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if p_date is null or p_day_type is null or char_length(trim(coalesce(p_reason, ''))) = 0
     or coalesce(p_ot_hours, 0) not between 0 and 24
     or (p_project is not null and public.project_firm(p_project) is distinct from v_firm) then
    raise exception 'invalid_input';
  end if;
  if public.is_period_locked(p_worker, p_contractor, p_date) then
    raise exception 'period_settled';
  end if;

  select * into d from public.attendance_days
  where worker_id is not distinct from p_worker and contractor_id is not distinct from p_contractor and date = p_date
  for update;
  v_flag := (d.id is null or d.day_type = 'absent') and p_day_type in ('present', 'present_1_5', 'present_2', 'present_ot');

  insert into public.attendance_days (firm_id, worker_id, contractor_id, project_id, date, day_type, ot_hours, set_by_office,
                                      flagged, flag_reason, reason, updated_by, updated_at)
  values (v_firm, p_worker, p_contractor, p_project, p_date, p_day_type,
          case when p_day_type = 'present_ot' then coalesce(p_ot_hours, 0) else 0 end, true,
          v_flag, case when v_flag then 'absent_to_present' end, trim(p_reason), auth.uid(), now())
  on conflict (worker_id, contractor_id, date) do update
    set day_type = excluded.day_type, ot_hours = excluded.ot_hours,
        ot_approved = case when excluded.ot_hours = public.attendance_days.ot_hours then public.attendance_days.ot_approved else false end,
        project_id = coalesce(excluded.project_id, public.attendance_days.project_id), set_by_office = true,
        flagged = public.attendance_days.flagged or excluded.flagged,
        flag_reason = coalesce(excluded.flag_reason, public.attendance_days.flag_reason),
        reason = excluded.reason, updated_by = auth.uid(), updated_at = now();
end;
$$;

create or replace function public.clear_attendance_flag(p_day uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  d public.attendance_days;
begin
  select * into d from public.attendance_days where id = p_day for update;
  if d.id is null or not public.has_role(d.firm_id, '{admin}') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(d.firm_id, false);
  update public.attendance_days set flagged = false, updated_by = auth.uid(), updated_at = now() where id = d.id;
end;
$$;

create or replace function public.approve_ot(p_day uuid, p_approved boolean)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  d public.attendance_days;
begin
  select * into d from public.attendance_days where id = p_day for update;
  if d.id is null or not public.has_permission(d.firm_id, 'attendance.correct')
     or not public.can_view_person(d.worker_id, d.contractor_id) or public.is_person_self(d.worker_id, d.contractor_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(d.firm_id, false);
  if public.is_period_locked(d.worker_id, d.contractor_id, d.date) then
    raise exception 'period_settled';
  end if;
  update public.attendance_days set ot_approved = coalesce(p_approved, false), updated_by = auth.uid(), updated_at = now()
  where id = d.id;
end;
$$;

-- One row per person with a punch, plan or day at the project on that date. OT only for office roles.
create or replace function public.attendance_board(p_project uuid, p_date date)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  v_office boolean;
begin
  if v_firm is null or not public.can_view_project(p_project) or not public.is_core_member(v_firm) then
    raise exception 'not_authorized';
  end if;
  v_office := public.has_permission(v_firm, 'attendance.correct');
  return query
  with people as (
    select worker_id, contractor_id from public.punches where project_id = p_project and public.ist_date(at) = p_date
    union select worker_id, contractor_id from public.work_plans where project_id = p_project and date = p_date and chowk_trade is null
    union select worker_id, contractor_id from public.attendance_days where project_id = p_project and date = p_date)
  select jsonb_build_object(
    'worker_id', pe.worker_id, 'contractor_id', pe.contractor_id,
    'name', coalesce((select name from public.workers where id = pe.worker_id), (select name from public.contractors where id = pe.contractor_id)),
    'planned', exists (select 1 from public.work_plans w where w.project_id = p_project and w.date = p_date
                       and (w.worker_id = pe.worker_id or w.contractor_id = pe.contractor_id)),
    'day', (select case when v_office then to_jsonb(d) else to_jsonb(d) - 'ot_hours' - 'ot_approved' end
            from public.attendance_days d
            where d.worker_id is not distinct from pe.worker_id and d.contractor_id is not distinct from pe.contractor_id and d.date = p_date),
    'punches', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'kind', p.kind, 'at', p.at, 'off_site', p.off_site,
                          'wrong_site', p.wrong_site, 'no_fix', p.no_fix, 'distance_m', p.distance_m, 'headcount', p.headcount,
                          'headcount_confirmed', p.headcount_confirmed, 'crew', p.marked_by is not null) order by p.at)
                        from public.punches p
                        where p.project_id = p_project and public.ist_date(p.at) = p_date
                          and (p.worker_id = pe.worker_id or p.contractor_id = pe.contractor_id)), '[]'))
  from people pe
  where public.can_view_person(pe.worker_id, pe.contractor_id);
end;
$$;

-- The caller's own month: days (without OT) and any open punch. Task 5 adds money totals.
create or replace function public.my_attendance(p_firm uuid, p_month date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_worker uuid := public.my_worker_id(p_firm);
  v_contractor uuid := case when v_worker is null then public.my_contractor_id(p_firm) end;
  v_open public.punches;
  v_start date := date_trunc('month', coalesce(p_month, current_date))::date;
begin
  if v_worker is null and v_contractor is null then
    raise exception 'not_authorized';
  end if;
  v_open := public.open_punch_in(v_worker, v_contractor, now());
  return jsonb_build_object(
    'worker_id', v_worker, 'contractor_id', v_contractor,
    'days', coalesce((select jsonb_agg(jsonb_build_object('date', d.date, 'day_type', d.day_type, 'project_id', d.project_id,
                                                          'flagged', d.flagged) order by d.date)
                      from public.attendance_days d
                      where d.worker_id is not distinct from v_worker and d.contractor_id is not distinct from v_contractor
                        and d.date >= v_start and d.date < (v_start + interval '1 month')::date), '[]'),
    'open_punch', case when v_open.id is not null
                       then jsonb_build_object('id', v_open.id, 'at', v_open.at, 'project_id', v_open.project_id) end);
end;
$$;

grant execute on function public.correct_attendance(uuid, uuid, date, public.attendance_day_type, text, numeric, uuid) to authenticated;
grant execute on function public.clear_attendance_flag(uuid) to authenticated;
grant execute on function public.approve_ot(uuid, boolean) to authenticated;
grant execute on function public.attendance_board(uuid, date) to authenticated;
grant execute on function public.my_attendance(uuid, date) to authenticated;
