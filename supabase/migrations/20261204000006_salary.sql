-- Monthly salary sheets: draft (regenerable) → approved (locks the month) → paid (creates salary payments).

-- Payments count from the last settlement; earnings from the later of the settlement and the first day worked.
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
                                         (select created_at::date from public.workers where id = p_worker)));
    select * into r from public.worker_pay(p_worker, v_from, v_to);
    v_earned := r.base_paise + r.ot_paise;
  else
    v_earned := coalesce((select sum(amount_paise) from public.payments
                          where contractor_id = p_contractor and status in ('pending', 'pending_verification', 'confirmed')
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

-- Settlements and approved (or paid) salary months are locked.
create or replace function public.is_period_locked(p_worker uuid, p_contractor uuid, p_date date)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.labour_settlements s
                 where s.worker_id is not distinct from p_worker and s.contractor_id is not distinct from p_contractor
                   and s.up_to >= p_date)
      or (p_worker is not null and exists (
            select 1 from public.salary_sheet_lines l join public.salary_sheets sh on sh.id = l.sheet_id
            where l.worker_id = p_worker and sh.status in ('approved', 'paid')
              and p_date >= sh.month and p_date < (sh.month + interval '1 month')::date));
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
                        where worker_id = w.id and status <> 'rejected'
                          and coalesce(paid_on, created_at::date) between v_start and v_end), 0);
    insert into public.salary_sheet_lines (firm_id, sheet_id, worker_id, paid_units, gross_paise, ot_paise, allowances_paise,
                                           deductions_paise, advance_recovered_paise, paid_in_month_paise, net_paise)
    values (p_firm, sh.id, w.id, r.units, r.base_paise, r.ot_paise, w.allowances_paise, w.deductions_paise, v_rec, v_paid,
            greatest(v_due - v_rec - v_paid, 0));
  end loop;
  return sh.id;
end;
$$;

create or replace function public.approve_salary_sheet(p_sheet uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  sh public.salary_sheets;
begin
  select * into sh from public.salary_sheets where id = p_sheet for update;
  if sh.id is null or not public.has_permission(sh.firm_id, 'payroll.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(sh.firm_id, false);
  if sh.status <> 'draft' then
    raise exception 'invalid_state';
  end if;
  update public.salary_sheets set status = 'approved', approved_by = auth.uid(), approved_at = now() where id = sh.id;
end;
$$;

create or replace function public.mark_salary_paid(p_sheet uuid, p_paid_on date, p_mode public.pay_mode)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  sh public.salary_sheets;
begin
  select * into sh from public.salary_sheets where id = p_sheet for update;
  if sh.id is null or not public.has_permission(sh.firm_id, 'payroll.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(sh.firm_id, false);
  if sh.status <> 'approved' then
    raise exception 'invalid_state';
  end if;
  if p_paid_on is null or p_mode is null then
    raise exception 'invalid_input';
  end if;
  insert into public.payments (firm_id, party, worker_id, kind, status, amount_paise, paid_on, mode, marked_paid_by,
                               salary_sheet_id, created_by)
  select sh.firm_id, 'worker', l.worker_id, 'salary', 'pending_verification', l.net_paise, p_paid_on, p_mode, auth.uid(),
         sh.id, auth.uid()
  from public.salary_sheet_lines l where l.sheet_id = sh.id and l.net_paise > 0;
  update public.salary_sheets set status = 'paid', paid_at = now() where id = sh.id;
end;
$$;

create or replace function public.get_salary_sheet(p_sheet uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  sh public.salary_sheets;
begin
  select * into sh from public.salary_sheets where id = p_sheet;
  if sh.id is null or not public.can_view_pay(sh.firm_id) then
    raise exception 'not_authorized';
  end if;
  return to_jsonb(sh) || jsonb_build_object('lines', coalesce((
    select jsonb_agg(to_jsonb(l) || jsonb_build_object('worker_name', w.name, 'pay_type', w.pay_type) order by w.name)
    from public.salary_sheet_lines l join public.workers w on w.id = l.worker_id where l.sheet_id = sh.id), '[]'));
end;
$$;

grant execute on function public.generate_salary_sheet(uuid, date) to authenticated;
grant execute on function public.approve_salary_sheet(uuid) to authenticated;
grant execute on function public.mark_salary_paid(uuid, date, public.pay_mode) to authenticated;
grant execute on function public.get_salary_sheet(uuid) to authenticated;
