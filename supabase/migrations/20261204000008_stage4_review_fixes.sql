-- Stage 4 review fixes.
-- C3 salary payments for an earlier sheet are not "paid in month" again; C4 sheet allowances/deductions count as
-- earned; I1 punch id re-checked under the person lock; I2 wage columns not selectable; I3 punch photos must exist
-- under the punch folder; I4 crew marking/derivation respect locks and dates; I5 contractor advances are advances;
-- I6 payments can be voided; I7 phone-less people visible to markers/planners; I10 monthly pay starts on joined_on.

alter table public.workers add column joined_on date not null default current_date;
update public.workers set joined_on = created_at::date;

revoke select on public.workers from authenticated, anon;
grant select (id, firm_id, user_id, name, phone, trade, pay_type, weekly_off, contractor_id, active, created_at, joined_on)
  on public.workers to authenticated;

create or replace function public.can_view_person(p_worker uuid, p_contractor uuid)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid;
  v_user uuid;
  v_gang uuid;
begin
  if num_nonnulls(p_worker, p_contractor) <> 1 then
    return false;
  end if;
  if p_worker is not null then
    select firm_id, user_id, contractor_id into v_firm, v_user, v_gang from public.workers where id = p_worker;
  else
    select firm_id, user_id into v_firm, v_user from public.contractors where id = p_contractor;
  end if;
  if v_firm is null or not public.is_firm_member(v_firm) then
    return false;
  end if;
  if v_user = auth.uid() or (v_gang is not null and v_gang = public.my_contractor_id(v_firm))
     or public.has_permission(v_firm, 'labour.manage') or public.has_permission(v_firm, 'payroll.manage') then
    return true;
  end if;
  if not public.is_core_member(v_firm) then
    return false;
  end if;
  if v_user is null and (public.has_permission(v_firm, 'attendance.mark') or public.has_permission(v_firm, 'plan.manage')) then
    return true; -- people without a phone are marked and planned by the site
  end if;
  return exists (select 1 from public.project_members pm where v_user is not null and pm.user_id = v_user
                 and public.can_view_project(pm.project_id))
      or exists (select 1 from public.punches p where (p.worker_id = p_worker or p.contractor_id = p_contractor)
                 and public.can_view_project(p.project_id))
      or exists (select 1 from public.work_plans w where (w.worker_id = p_worker or w.contractor_id = p_contractor)
                 and public.can_view_project(w.project_id));
end;
$$;

create or replace function public.upsert_worker(p_firm uuid, p_worker jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_worker, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_type public.pay_type;
  v_daily bigint;
  v_monthly bigint;
  v_ot bigint;
  v_allow bigint;
  v_deduct bigint;
  v_max bigint;
  v_off int[];
  v_active boolean;
  v_joined date;
  v_user uuid := public.try_uuid(v ->> 'user_id');
  v_contractor uuid := public.try_uuid(v ->> 'contractor_id');
begin
  if not public.has_permission(p_firm, 'labour.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  begin
    v_type := coalesce(nullif(v ->> 'pay_type', ''), 'daily')::public.pay_type;
    v_daily := nullif(v ->> 'daily_wage_paise', '')::bigint;
    v_monthly := nullif(v ->> 'monthly_salary_paise', '')::bigint;
    v_ot := coalesce(nullif(v ->> 'ot_rate_paise', '')::bigint, 0);
    v_allow := coalesce(nullif(v ->> 'allowances_paise', '')::bigint, 0);
    v_deduct := coalesce(nullif(v ->> 'deductions_paise', '')::bigint, 0);
    v_max := coalesce(nullif(v ->> 'max_advance_paise', '')::bigint, 0);
    v_off := coalesce((select array_agg(x::int) from jsonb_array_elements_text(v -> 'weekly_off') x), '{0}');
    v_active := coalesce((v ->> 'active')::boolean, true);
    v_joined := nullif(v ->> 'joined_on', '')::date;
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_name) not between 2 and 120
     or (v_type = 'daily' and v_daily is null) or (v_type = 'monthly' and v_monthly is null)
     or least(coalesce(v_daily, 0), coalesce(v_monthly, 0), v_ot, v_allow, v_deduct, v_max) < 0
     or exists (select 1 from unnest(v_off) d where d not between 0 and 6)
     or (v_contractor is not null and not exists (select 1 from public.contractors where id = v_contractor and firm_id = p_firm)) then
    raise exception 'invalid_input';
  end if;
  perform public.assert_linkable_user(p_firm, v_user, 'workers', v_id);

  if v_id is null then
    insert into public.workers (firm_id, user_id, name, phone, trade, pay_type, daily_wage_paise, monthly_salary_paise,
                                ot_rate_paise, allowances_paise, deductions_paise, max_advance_paise, weekly_off,
                                contractor_id, active, joined_on)
    values (p_firm, v_user, v_name, nullif(trim(coalesce(v ->> 'phone', '')), ''), nullif(trim(coalesce(v ->> 'trade', '')), ''),
            v_type, v_daily, v_monthly, v_ot, v_allow, v_deduct, v_max, v_off, v_contractor, v_active,
            coalesce(v_joined, current_date))
    returning id into v_id;
  else
    update public.workers
    set user_id = v_user, name = v_name, phone = nullif(trim(coalesce(v ->> 'phone', '')), ''),
        trade = nullif(trim(coalesce(v ->> 'trade', '')), ''), pay_type = v_type, daily_wage_paise = v_daily,
        monthly_salary_paise = v_monthly, ot_rate_paise = v_ot, allowances_paise = v_allow, deductions_paise = v_deduct,
        max_advance_paise = v_max, weekly_off = v_off, contractor_id = v_contractor, active = v_active,
        joined_on = coalesce(v_joined, joined_on)
    where id = v_id and firm_id = p_firm;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.derive_day(p_worker uuid, p_contractor uuid, p_date date)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_in public.punches;
begin
  if public.is_period_locked(p_worker, p_contractor, p_date) then
    return; -- settled or salary-approved days don't change
  end if;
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
     or exists (select 1 from unnest(v_photos) x
                where left(x, char_length(v_firm::text || '/attendance/' || v_id::text || '/'))
                        <> v_firm::text || '/attendance/' || v_id::text || '/'
                   or not exists (select 1 from storage.objects o where o.bucket_id = 'project-files' and o.name = x))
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
  select * into v_existing from public.punches where id = v_id; -- a racing send of the same punch got here first
  if v_existing.id is not null then
    if v_existing.created_by is distinct from auth.uid() then
      raise exception 'not_authorized';
    end if;
    return v_existing.id;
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
        <> (select count(distinct x) from unnest(p_worker_ids) x)
     or p_date not between public.ist_date(now()) - 7 and public.ist_date(now()) then
    raise exception 'invalid_input';
  end if;
  if exists (select 1 from unnest(p_worker_ids) x where public.is_period_locked(x, null, p_date)) then
    raise exception 'period_settled';
  end if;
  if left(p_photo_path, char_length(v_firm::text || '/attendance/')) <> v_firm::text || '/attendance/'
     or not exists (select 1 from storage.objects o where o.bucket_id = 'project-files' and o.name = p_photo_path) then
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
          flagged = public.attendance_days.flagged
                    or (public.attendance_days.day_type = 'absent' and excluded.day_type in ('present', 'present_1_5', 'present_2', 'present_ot')),
          flag_reason = case when public.attendance_days.day_type = 'absent'
                              and excluded.day_type in ('present', 'present_1_5', 'present_2', 'present_ot')
                             then 'absent_to_present' else public.attendance_days.flag_reason end,
          updated_by = auth.uid(), updated_at = now();
    n := n + 1;
  end loop;
  return n;
end;
$$;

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
      and not public.is_period_locked(i.worker_id, i.contractor_id, public.ist_date(i.at))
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

create or replace function public.worker_pay(p_worker uuid, p_from date, p_to date)
returns table (units numeric, base_paise bigint, ot_paise bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  w public.workers;
begin
  select * into w from public.workers where id = p_worker;
  return query
  with days as (
    select d.date, d.day_type, d.ot_hours, d.ot_approved from public.attendance_days d
    where d.worker_id = p_worker and d.date between p_from and p_to
    union all
    select g::date, case when exists (select 1 from public.firm_holidays h where h.firm_id = w.firm_id and h.date = g::date)
                         then 'holiday'::public.attendance_day_type else 'week_off'::public.attendance_day_type end, 0, false
    from generate_series(p_from, p_to, interval '1 day') g
    where w.pay_type = 'monthly' and g::date >= w.joined_on
      and not exists (select 1 from public.attendance_days d where d.worker_id = p_worker and d.date = g::date)
      and (extract(dow from g)::int = any (w.weekly_off)
           or exists (select 1 from public.firm_holidays h where h.firm_id = w.firm_id and h.date = g::date)))
  select coalesce(sum(public.day_units(x.day_type, w.pay_type)), 0),
         coalesce(round(sum(public.day_units(x.day_type, w.pay_type) * public.day_rate_paise(w, x.date))), 0)::bigint,
         coalesce(round(sum(case when x.day_type = 'present_ot' and x.ot_approved then x.ot_hours * w.ot_rate_paise else 0 end)), 0)::bigint
  from days x;
end;
$$;

create or replace function public.person_balance(p_worker uuid, p_contractor uuid, p_before date default null)
returns table (earned bigint, paid bigint, in_process bigint, advance bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.person_firm(p_worker, p_contractor);
  s public.labour_settlements := public.last_settlement(p_worker, p_contractor);
  v_pay_from date := coalesce(s.up_to + 1, '-infinity'::date);
  v_from date;
  v_to date := coalesce(p_before - 1, current_date);
  v_earned bigint;
  v_paid bigint;
  v_proc bigint;
  r record;
begin
  if v_firm is null or num_nonnulls(p_worker, p_contractor) <> 1
     or not (public.can_view_pay(v_firm) or public.has_permission(v_firm, 'labour.manage')
             or public.is_person_self(p_worker, p_contractor)) then
    raise exception 'not_authorized';
  end if;
  if p_worker is not null then
    v_from := coalesce(s.up_to + 1, least((select min(date) from public.attendance_days where worker_id = p_worker),
                                         (select joined_on from public.workers where id = p_worker)));
    select * into r from public.worker_pay(p_worker, v_from, v_to);
    v_earned := r.base_paise + r.ot_paise
      + coalesce((select sum(l.allowances_paise - l.deductions_paise)
                  from public.salary_sheet_lines l join public.salary_sheets sh on sh.id = l.sheet_id
                  where l.worker_id = p_worker and sh.status in ('approved', 'paid')
                    and (s.up_to is null or sh.month > s.up_to) and sh.month <= v_to), 0);
  else
    v_earned := coalesce((select sum(amount_paise) from public.payments
                          where contractor_id = p_contractor and kind = 'contractor_request'
                            and status in ('pending', 'pending_verification', 'confirmed')
                            and coalesce(paid_on, created_at::date) between v_pay_from and v_to), 0);
  end if;
  v_earned := v_earned + coalesce(s.balance_paise, 0);
  select coalesce(sum(amount_paise) filter (where status = 'confirmed'), 0),
         coalesce(sum(amount_paise) filter (where status in ('pending', 'pending_verification')), 0)
  into v_paid, v_proc
  from public.payments
  where worker_id is not distinct from p_worker and contractor_id is not distinct from p_contractor
    and coalesce(paid_on, created_at::date) between v_pay_from and v_to;
  return query select v_earned, v_paid, v_proc, greatest(v_paid + v_proc - v_earned, 0);
end;
$$;

create or replace function public.generate_salary_sheet(p_firm uuid, p_month date)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_start date := date_trunc('month', p_month)::date;
  v_end date := (date_trunc('month', p_month) + interval '1 month - 1 day')::date;
  sh public.salary_sheets;
  w public.workers;
  r record;
  b record;
  v_due bigint;
  v_rec bigint;
  v_paid bigint;
begin
  if not public.has_permission(p_firm, 'payroll.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  if p_month is null then
    raise exception 'invalid_input';
  end if;
  select * into sh from public.salary_sheets where firm_id = p_firm and month = v_start for update;
  if sh.id is not null and sh.status <> 'draft' then
    raise exception 'invalid_state';
  end if;
  if sh.id is null then
    insert into public.salary_sheets (firm_id, month) values (p_firm, v_start) returning * into sh;
  else
    delete from public.salary_sheet_lines where sheet_id = sh.id;
  end if;

  for w in select * from public.workers x where x.firm_id = p_firm and x.active
             and (x.pay_type = 'monthly' or exists (select 1 from public.attendance_days d where d.worker_id = x.id
                                                    and d.date between v_start and v_end)) loop
    select * into r from public.worker_pay(w.id, v_start, v_end);
    select * into b from public.person_balance(w.id, null, v_start);
    v_due := greatest(r.base_paise + r.ot_paise + w.allowances_paise - w.deductions_paise, 0);
    v_rec := least(b.advance, v_due);
    v_paid := coalesce((select sum(amount_paise) from public.payments
                        where worker_id = w.id and status <> 'rejected' and salary_sheet_id is null
                          and coalesce(paid_on, created_at::date) between v_start and v_end), 0);
    insert into public.salary_sheet_lines (firm_id, sheet_id, worker_id, paid_units, gross_paise, ot_paise, allowances_paise,
                                           deductions_paise, advance_recovered_paise, paid_in_month_paise, net_paise)
    values (p_firm, sh.id, w.id, r.units, r.base_paise, r.ot_paise, w.allowances_paise, w.deductions_paise, v_rec, v_paid,
            greatest(v_due - v_rec - v_paid, 0));
  end loop;
  return sh.id;
end;
$$;


-- Voids a payment entered by mistake (not by the person who marked it paid, unless admin).
create or replace function public.reject_payment(p_payment uuid, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  p public.payments;
begin
  select * into p from public.payments where id = p_payment for update;
  if p.id is null or not public.has_permission(p.firm_id, 'payroll.manage')
     or (p.marked_paid_by = auth.uid() and not public.has_role(p.firm_id, '{admin}')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p.firm_id, false);
  if p.status not in ('pending', 'pending_verification') then
    raise exception 'invalid_state';
  end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'invalid_input';
  end if;
  update public.payments set status = 'rejected', note = concat_ws(' · ', note, 'Voided: ' || trim(p_reason)) where id = p.id;
end;
$$;

grant execute on function public.reject_payment(uuid, text) to authenticated;
