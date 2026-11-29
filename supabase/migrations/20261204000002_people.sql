-- Workers and contractors (a login is optional), firm holidays, and the caller's own labour profile.

create or replace function public.can_see_pay_of(p_firm uuid, p_worker uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select public.can_view_pay(p_firm) or public.has_permission(p_firm, 'labour.manage')
      or public.is_person_self(p_worker, null);
$$;

-- Validates a login to link: an active member of the firm, not linked to another record of this table.
create or replace function public.assert_linkable_user(p_firm uuid, p_user uuid, p_table text, p_except uuid)
returns void language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_user is null then
    return;
  end if;
  if not exists (select 1 from public.firm_memberships where firm_id = p_firm and user_id = p_user and status = 'active')
     or (p_table = 'workers' and exists (select 1 from public.workers where firm_id = p_firm and user_id = p_user and id is distinct from p_except))
     or (p_table = 'contractors' and exists (select 1 from public.contractors where firm_id = p_firm and user_id = p_user and id is distinct from p_except)) then
    raise exception 'invalid_input';
  end if;
end;
$$;

-- p_worker keys: id?, name, phone, trade, pay_type, daily_wage_paise, monthly_salary_paise, ot_rate_paise,
-- allowances_paise, deductions_paise, max_advance_paise, weekly_off, contractor_id, user_id, active.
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
                                contractor_id, active)
    values (p_firm, v_user, v_name, nullif(trim(coalesce(v ->> 'phone', '')), ''), nullif(trim(coalesce(v ->> 'trade', '')), ''),
            v_type, v_daily, v_monthly, v_ot, v_allow, v_deduct, v_max, v_off, v_contractor, v_active)
    returning id into v_id;
  else
    update public.workers
    set user_id = v_user, name = v_name, phone = nullif(trim(coalesce(v ->> 'phone', '')), ''),
        trade = nullif(trim(coalesce(v ->> 'trade', '')), ''), pay_type = v_type, daily_wage_paise = v_daily,
        monthly_salary_paise = v_monthly, ot_rate_paise = v_ot, allowances_paise = v_allow, deductions_paise = v_deduct,
        max_advance_paise = v_max, weekly_off = v_off, contractor_id = v_contractor, active = v_active
    where id = v_id and firm_id = p_firm;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

-- p_contractor keys: id?, name, phone, trade, user_id, active.
create or replace function public.upsert_contractor(p_firm uuid, p_contractor jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_contractor, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_user uuid := public.try_uuid(v ->> 'user_id');
  v_active boolean;
begin
  if not public.has_permission(p_firm, 'labour.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  begin
    v_active := coalesce((v ->> 'active')::boolean, true);
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;
  perform public.assert_linkable_user(p_firm, v_user, 'contractors', v_id);
  if v_id is null then
    insert into public.contractors (firm_id, user_id, name, phone, trade, active)
    values (p_firm, v_user, v_name, nullif(trim(coalesce(v ->> 'phone', '')), ''), nullif(trim(coalesce(v ->> 'trade', '')), ''), v_active)
    returning id into v_id;
  else
    update public.contractors
    set user_id = v_user, name = v_name, phone = nullif(trim(coalesce(v ->> 'phone', '')), ''),
        trade = nullif(trim(coalesce(v ->> 'trade', '')), ''), active = v_active
    where id = v_id and firm_id = p_firm;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

-- The worker with pay fields hidden unless the caller handles pay or is the worker.
create or replace function public.get_worker(p_worker uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  w public.workers;
begin
  select * into w from public.workers where id = p_worker;
  if w.id is null or not public.can_view_person(w.id, null) then
    raise exception 'not_authorized';
  end if;
  if public.can_see_pay_of(w.firm_id, w.id) then
    return to_jsonb(w) || jsonb_build_object('can_view_pay', true);
  end if;
  return to_jsonb(w) || jsonb_build_object('daily_wage_paise', null, 'monthly_salary_paise', null, 'ot_rate_paise', null,
    'allowances_paise', null, 'deductions_paise', null, 'max_advance_paise', null, 'can_view_pay', false);
end;
$$;

-- Workers and contractors the caller can see, each with "kind" and masked pay.
create or replace function public.list_people(p_firm uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select public.get_worker(w.id) || jsonb_build_object('kind', 'worker',
           'contractor_name', (select name from public.contractors c where c.id = w.contractor_id))
  from public.workers w where w.firm_id = p_firm and public.can_view_person(w.id, null)
  union all
  select to_jsonb(c) || jsonb_build_object('kind', 'contractor')
  from public.contractors c where c.firm_id = p_firm and public.can_view_person(null, c.id);
end;
$$;

-- A null p_name removes the holiday.
create or replace function public.set_holiday(p_firm uuid, p_date date, p_name text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.has_permission(p_firm, 'payroll.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  if p_date is null then
    raise exception 'invalid_input';
  end if;
  if nullif(trim(coalesce(p_name, '')), '') is null then
    delete from public.firm_holidays where firm_id = p_firm and date = p_date;
  else
    insert into public.firm_holidays (firm_id, date, name) values (p_firm, p_date, trim(p_name))
    on conflict (firm_id, date) do update set name = excluded.name;
  end if;
end;
$$;

create or replace function public.my_labour_profile(p_firm uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select case when w.id is null and c.id is null then null
    else jsonb_build_object('worker_id', w.id, 'contractor_id', c.id, 'name', coalesce(w.name, c.name)) end
  from (select public.my_worker_id(p_firm) as wid, public.my_contractor_id(p_firm) as cid) ids
  left join public.workers w on w.id = ids.wid
  left join public.contractors c on c.id = ids.cid;
$$;

grant execute on function public.upsert_worker(uuid, jsonb) to authenticated;
grant execute on function public.upsert_contractor(uuid, jsonb) to authenticated;
grant execute on function public.get_worker(uuid) to authenticated;
grant execute on function public.list_people(uuid) to authenticated;
grant execute on function public.set_holiday(uuid, date, text) to authenticated;
grant execute on function public.my_labour_profile(uuid) to authenticated;
