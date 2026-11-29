-- Pay from attendance, person balances, payments (wage, advance, contractor requests, chowk), settlements.

-- Paid units for a day type: the table in the Stage 4 plan's Global Constraints.
create or replace function public.day_units(p_type public.attendance_day_type, p_pay public.pay_type)
returns numeric language sql immutable set search_path = ''
as $$
  select case p_type
    when 'present' then 1 when 'present_ot' then 1 when 'half' then 0.5 when 'missed_punch_out' then 0.5
    when 'present_1_5' then 1.5 when 'present_2' then 2
    when 'paid_leave' then case when p_pay = 'monthly' then 1 else 0 end
    when 'week_off' then case when p_pay = 'monthly' then 1 else 0 end
    when 'holiday' then case when p_pay = 'monthly' then 1 else 0 end
    else 0 end;
$$;

create or replace function public.day_rate_paise(w public.workers, p_date date)
returns numeric language sql immutable set search_path = ''
as $$
  select case when w.pay_type = 'monthly'
    then coalesce(w.monthly_salary_paise, 0)::numeric
         / extract(day from (date_trunc('month', p_date) + interval '1 month - 1 day'))
    else coalesce(w.daily_wage_paise, 0)::numeric end;
$$;

-- Units, base pay and approved OT for a worker over a date range. Monthly staff get unrecorded weekly-off days
-- and firm holidays paid. Internal.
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
    where w.pay_type = 'monthly'
      and not exists (select 1 from public.attendance_days d where d.worker_id = p_worker and d.date = g::date)
      and (extract(dow from g)::int = any (w.weekly_off)
           or exists (select 1 from public.firm_holidays h where h.firm_id = w.firm_id and h.date = g::date)))
  select coalesce(sum(public.day_units(x.day_type, w.pay_type)), 0),
         coalesce(round(sum(public.day_units(x.day_type, w.pay_type) * public.day_rate_paise(w, x.date))), 0)::bigint,
         coalesce(round(sum(case when x.day_type = 'present_ot' and x.ot_approved then x.ot_hours * w.ot_rate_paise else 0 end)), 0)::bigint
  from days x;
end;
$$;

create or replace function public.worker_earnings(p_worker uuid, p_from date, p_to date)
returns bigint language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.person_firm(p_worker, null);
  r record;
begin
  if v_firm is null or not public.can_see_pay_of(v_firm, p_worker) then
    raise exception 'not_authorized';
  end if;
  select * into r from public.worker_pay(p_worker, p_from, p_to);
  return r.base_paise + r.ot_paise;
end;
$$;

create or replace function public.last_settlement(p_worker uuid, p_contractor uuid)
returns public.labour_settlements language sql stable security definer set search_path = ''
as $$
  select * from public.labour_settlements
  where worker_id is not distinct from p_worker and contractor_id is not distinct from p_contractor
  order by up_to desc limit 1;
$$;

-- Everything after the last settlement (and before p_before when given).
create or replace function public.person_balance(p_worker uuid, p_contractor uuid, p_before date default null)
returns table (earned bigint, paid bigint, in_process bigint, advance bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.person_firm(p_worker, p_contractor);
  s public.labour_settlements := public.last_settlement(p_worker, p_contractor);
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
                                         (select created_at::date from public.workers where id = p_worker)));
    select * into r from public.worker_pay(p_worker, v_from, v_to);
    v_earned := r.base_paise + r.ot_paise;
  else
    v_from := coalesce(s.up_to + 1, '-infinity'::date);
    v_earned := coalesce((select sum(amount_paise) from public.payments
                          where contractor_id = p_contractor and status in ('pending', 'pending_verification', 'confirmed')
                            and coalesce(paid_on, created_at::date) between v_from and v_to), 0);
  end if;
  v_earned := v_earned + coalesce(s.balance_paise, 0);
  select coalesce(sum(amount_paise) filter (where status = 'confirmed'), 0),
         coalesce(sum(amount_paise) filter (where status in ('pending', 'pending_verification')), 0)
  into v_paid, v_proc
  from public.payments
  where worker_id is not distinct from p_worker and contractor_id is not distinct from p_contractor
    and (p_worker is not null or p_contractor is not null)
    and coalesce(paid_on, created_at::date) between v_from and v_to;
  return query select v_earned, v_paid, v_proc, greatest(v_paid + v_proc - v_earned, 0);
end;
$$;

-- p_payment keys: party (worker|contractor), worker_id|contractor_id, kind (wage|advance), amount_paise, paid_on,
-- mode, reference?, project_id?, note?. Recorded as pending_verification.
create or replace function public.record_payment(p_firm uuid, p_payment jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_payment, '{}');
  v_party public.payment_party;
  v_kind public.payment_kind;
  v_amount bigint;
  v_on date;
  v_mode public.pay_mode;
  v_worker uuid := public.try_uuid(v ->> 'worker_id');
  v_contractor uuid := public.try_uuid(v ->> 'contractor_id');
  v_project uuid := public.try_uuid(v ->> 'project_id');
  b record;
  v_max bigint;
  v_id uuid;
begin
  if not public.has_permission(p_firm, 'payroll.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  begin
    v_party := (v ->> 'party')::public.payment_party;
    v_kind := (v ->> 'kind')::public.payment_kind;
    v_amount := (v ->> 'amount_paise')::bigint;
    v_on := (v ->> 'paid_on')::date;
    v_mode := (v ->> 'mode')::public.pay_mode;
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_party not in ('worker', 'contractor') or v_kind not in ('wage', 'advance') or coalesce(v_amount, 0) <= 0
     or v_on is null or v_mode is null
     or (v_party = 'worker' and (v_contractor is not null or public.person_firm(v_worker, null) is distinct from p_firm))
     or (v_party = 'contractor' and (v_worker is not null or public.person_firm(null, v_contractor) is distinct from p_firm))
     or (v_project is not null and public.project_firm(v_project) is distinct from p_firm) then
    raise exception 'invalid_input';
  end if;
  if public.is_period_locked(v_worker, v_contractor, v_on) then
    raise exception 'period_settled';
  end if;
  if v_party = 'worker' then
    select max_advance_paise into v_max from public.workers where id = v_worker for no key update;
    select * into b from public.person_balance(v_worker, null);
    if b.paid + b.in_process + v_amount - b.earned > v_max then
      raise exception 'advance_limit';
    end if;
  end if;
  insert into public.payments (firm_id, party, worker_id, contractor_id, project_id, kind, status, amount_paise, note,
                               paid_on, mode, reference, marked_paid_by, created_by)
  values (p_firm, v_party, v_worker, v_contractor, v_project, v_kind, 'pending_verification', v_amount,
          nullif(trim(coalesce(v ->> 'note', '')), ''), v_on, v_mode, nullif(trim(coalesce(v ->> 'reference', '')), ''),
          auth.uid(), auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.create_contractor_request(p_firm uuid, p_project uuid, p_amount bigint,
                                                            p_kind public.contractor_request_kind, p_stage public.request_stage,
                                                            p_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_contractor uuid := public.my_contractor_id(p_firm);
  v_id uuid;
begin
  if v_contractor is null or public.project_firm(p_project) is distinct from p_firm
     or not exists (select 1 from public.project_members where project_id = p_project and user_id = auth.uid()) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, true);
  if coalesce(p_amount, 0) <= 0 or p_kind is null or p_stage is null then
    raise exception 'invalid_input';
  end if;
  insert into public.payments (firm_id, party, contractor_id, project_id, kind, status, amount_paise, request_kind, stage, note, created_by)
  values (p_firm, 'contractor', v_contractor, p_project, 'contractor_request', 'requested', p_amount, p_kind, p_stage,
          nullif(trim(coalesce(p_note, '')), ''), auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.decide_contractor_request(p_payment uuid, p_approve boolean, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  p public.payments;
begin
  select * into p from public.payments where id = p_payment for update;
  if p.id is null or not (public.has_permission(p.firm_id, 'approvals.approve') or public.has_permission(p.firm_id, 'payroll.manage')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p.firm_id, false);
  if p.status <> 'requested' then
    raise exception 'invalid_state';
  end if;
  if not coalesce(p_approve, false) and char_length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'invalid_input';
  end if;
  update public.payments
  set status = case when p_approve then 'pending'::public.payment_status else 'rejected'::public.payment_status end,
      note = case when p_approve then note else concat_ws(' · ', note, 'Rejected: ' || trim(p_reason)) end
  where id = p.id;
end;
$$;

create or replace function public.mark_payment_paid(p_payment uuid, p_paid_on date, p_mode public.pay_mode, p_reference text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  p public.payments;
begin
  select * into p from public.payments where id = p_payment for update;
  if p.id is null or not public.has_permission(p.firm_id, 'payroll.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p.firm_id, false);
  if p.status <> 'pending' then
    raise exception 'invalid_state';
  end if;
  if p_paid_on is null or p_mode is null then
    raise exception 'invalid_input';
  end if;
  if (p.party <> 'chowk' and public.is_period_locked(p.worker_id, p.contractor_id, p_paid_on))
     or (p.party = 'chowk' and exists (select 1 from public.labour_settlements s where s.firm_id = p.firm_id
                                       and s.worker_id is null and s.contractor_id is null and s.up_to >= p_paid_on)) then
    raise exception 'period_settled';
  end if;
  update public.payments
  set status = 'pending_verification', paid_on = p_paid_on, mode = p_mode,
      reference = nullif(trim(coalesce(p_reference, '')), ''), marked_paid_by = auth.uid()
  where id = p.id;
end;
$$;

create or replace function public.confirm_payment(p_payment uuid)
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
  if p.status <> 'pending_verification' then
    raise exception 'invalid_state';
  end if;
  update public.payments set status = 'confirmed', confirmed_by = auth.uid() where id = p.id;
end;
$$;

create or replace function public.add_chowk_entry(p_project uuid, p_date date, p_trade text, p_headcount int, p_rate bigint, p_days numeric)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  v_id uuid;
  v_amount bigint;
begin
  if v_firm is null or not public.can_view_project(p_project)
     or not (public.has_permission(v_firm, 'labour.manage') or public.has_permission(v_firm, 'attendance.mark')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if p_date is null or char_length(trim(coalesce(p_trade, ''))) not between 1 and 60 or coalesce(p_headcount, 0) <= 0
     or coalesce(p_rate, -1) < 0 or coalesce(p_days, 0) <= 0 then
    raise exception 'invalid_input';
  end if;
  if exists (select 1 from public.labour_settlements s where s.firm_id = v_firm and s.worker_id is null
             and s.contractor_id is null and s.up_to >= p_date) then
    raise exception 'period_settled';
  end if;
  insert into public.chowk_entries (firm_id, project_id, date, trade, headcount, rate_paise, days, created_by)
  values (v_firm, p_project, p_date, trim(p_trade), p_headcount, p_rate, p_days, auth.uid())
  returning id, amount_paise into v_id, v_amount;
  if v_amount > 0 then
    insert into public.payments (firm_id, party, chowk_entry_id, project_id, kind, status, amount_paise, note, created_by)
    values (v_firm, 'chowk', v_id, p_project, 'chowk', 'pending', v_amount, trim(p_trade), auth.uid());
  end if;
  return v_id;
end;
$$;

-- Settles a worker or contractor (or, with both null, the firm's chowk labour) up to a date.
create or replace function public.settle_party(p_worker uuid, p_contractor uuid, p_up_to date, p_write_off boolean, p_reason text,
                                              p_firm uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid;
  s public.labour_settlements;
  b record;
  v_balance bigint := 0;
  v_id uuid;
begin
  if num_nonnulls(p_worker, p_contractor) = 2 then
    raise exception 'invalid_input';
  end if;
  v_firm := case when num_nonnulls(p_worker, p_contractor) = 0 then p_firm else public.person_firm(p_worker, p_contractor) end;
  if v_firm is null or not public.has_permission(v_firm, 'payroll.manage')
     or (coalesce(p_write_off, false) and not public.has_role(v_firm, '{admin}')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  select * into s from public.labour_settlements
  where firm_id = v_firm and worker_id is not distinct from p_worker and contractor_id is not distinct from p_contractor
  order by up_to desc limit 1;
  if p_up_to is null or (s.id is not null and p_up_to <= s.up_to)
     or (coalesce(p_write_off, false) and char_length(trim(coalesce(p_reason, ''))) = 0) then
    raise exception 'invalid_input';
  end if;
  if num_nonnulls(p_worker, p_contractor) = 1 and not coalesce(p_write_off, false) then
    select * into b from public.person_balance(p_worker, p_contractor, p_up_to + 1);
    v_balance := b.earned - b.paid - b.in_process;
  end if;
  insert into public.labour_settlements (firm_id, worker_id, contractor_id, up_to, balance_paise, written_off, reason, created_by)
  values (v_firm, p_worker, p_contractor, p_up_to, v_balance, coalesce(p_write_off, false),
          nullif(trim(coalesce(p_reason, '')), ''), auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- p_filter: to_approve | to_pay | to_confirm | all.
create or replace function public.list_payments(p_firm uuid, p_filter text)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_pay boolean := public.can_view_pay(p_firm);
  v_approve boolean := public.has_permission(p_firm, 'approvals.approve');
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  if p_filter is null or p_filter not in ('to_approve', 'to_pay', 'to_confirm', 'all') then
    raise exception 'invalid_input';
  end if;
  return query
  select to_jsonb(p) || jsonb_build_object(
    'party_name', coalesce((select name from public.workers where id = p.worker_id),
                           (select name from public.contractors where id = p.contractor_id),
                           (select trade || ' × ' || headcount from public.chowk_entries where id = p.chowk_entry_id)),
    'project_name', (select name from public.projects where id = p.project_id),
    'marked_by_me', p.marked_paid_by = auth.uid())
  from public.payments p
  where p.firm_id = p_firm
    and (v_pay or public.is_person_self(p.worker_id, p.contractor_id) or (v_approve and p.status = 'requested'))
    and case p_filter
      when 'to_approve' then p.status = 'requested'
      when 'to_pay' then p.status = 'pending'
      when 'to_confirm' then p.status = 'pending_verification'
      else true end
  order by p.created_at desc;
end;
$$;

-- The caller's own month, now with money totals.
create or replace function public.my_attendance(p_firm uuid, p_month date)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_worker uuid := public.my_worker_id(p_firm);
  v_contractor uuid := case when v_worker is null then public.my_contractor_id(p_firm) end;
  v_open public.punches;
  v_start date := date_trunc('month', coalesce(p_month, current_date))::date;
  b record;
begin
  if v_worker is null and v_contractor is null then
    raise exception 'not_authorized';
  end if;
  v_open := public.open_punch_in(v_worker, v_contractor, now());
  select * into b from public.person_balance(v_worker, v_contractor);
  return jsonb_build_object(
    'worker_id', v_worker, 'contractor_id', v_contractor,
    'days', coalesce((select jsonb_agg(jsonb_build_object('date', d.date, 'day_type', d.day_type, 'project_id', d.project_id,
                                                          'flagged', d.flagged) order by d.date)
                      from public.attendance_days d
                      where d.worker_id is not distinct from v_worker and d.contractor_id is not distinct from v_contractor
                        and d.date >= v_start and d.date < (v_start + interval '1 month')::date), '[]'),
    'open_punch', case when v_open.id is not null
                       then jsonb_build_object('id', v_open.id, 'at', v_open.at, 'project_id', v_open.project_id) end,
    'earned_paise', b.earned, 'paid_paise', b.paid, 'in_process_paise', b.in_process, 'advance_paise', b.advance);
end;
$$;

grant execute on function public.worker_earnings(uuid, date, date) to authenticated;
grant execute on function public.person_balance(uuid, uuid, date) to authenticated;
grant execute on function public.record_payment(uuid, jsonb) to authenticated;
grant execute on function public.create_contractor_request(uuid, uuid, bigint, public.contractor_request_kind, public.request_stage, text) to authenticated;
grant execute on function public.decide_contractor_request(uuid, boolean, text) to authenticated;
grant execute on function public.mark_payment_paid(uuid, date, public.pay_mode, text) to authenticated;
grant execute on function public.confirm_payment(uuid) to authenticated;
grant execute on function public.add_chowk_entry(uuid, date, text, int, bigint, numeric) to authenticated;
grant execute on function public.settle_party(uuid, uuid, date, boolean, text, uuid) to authenticated;
grant execute on function public.list_payments(uuid, text) to authenticated;
