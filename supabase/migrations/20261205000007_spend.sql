-- Stage 5: spend per project per cost head (computed, never typed), budget flags, budget-aware project
-- health and the Home money alerts.

-- Labour cost at a project: day pay of worker attendance days there, plus chowk entries. Internal.
create or replace function public.project_labour_cost(p_project uuid)
returns bigint language sql stable security definer set search_path = ''
as $$
  select coalesce((select sum(round(public.day_units(d.day_type, w.pay_type) * public.day_rate_paise(w, d.date)))
                   from public.attendance_days d join public.workers w on w.id = d.worker_id
                   where d.project_id = p_project), 0)::bigint
       + coalesce((select sum(amount_paise) from public.chowk_entries where project_id = p_project), 0)::bigint
$$;

-- Spend of one head at one project. Internal.
create or replace function public.head_spent(p_project uuid, p_head uuid)
returns bigint language plpgsql stable security definer set search_path = ''
as $$
declare
  v_key text;
  v_total bigint;
begin
  select system_key into v_key from public.cost_heads where id = p_head;
  v_total := coalesce((select sum(amount_paise) from public.expenses
                       where project_id = p_project and cost_head_id = p_head and status = 'approved'), 0)
           + coalesce((select sum(total_paise) from public.purchase_bills
                       where project_id = p_project and cost_head_id = p_head and not cancelled), 0);
  if v_key = 'labour' then
    v_total := v_total + public.project_labour_cost(p_project);
  elsif v_key = 'contractor' then
    v_total := v_total + coalesce((select sum(amount_paise) from public.payments
                                   where project_id = p_project and kind = 'contractor_request'
                                     and status in ('pending', 'pending_verification', 'confirmed')), 0);
  end if;
  return v_total;
end;
$$;

create or replace function public.head_over_budget(p_project uuid, p_head uuid, p_extra bigint)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((select public.head_spent(p_project, p_head) + coalesce(p_extra, 0) > b.amount_paise
                   from public.project_budgets b where b.project_id = p_project and b.cost_head_id = p_head), false)
$$;

-- Value of the project's POs that are not cancelled and have no live bill. Internal.
create or replace function public.project_committed(p_project uuid)
returns bigint language sql stable security definer set search_path = ''
as $$
  select coalesce(round(sum(l.qty * l.rate_paise)), 0)::bigint
  from public.purchase_orders o join public.purchase_order_lines l on l.po_id = o.id
  where o.project_id = p_project and o.status <> 'cancelled'
    and not exists (select 1 from public.purchase_bills b where b.po_id = o.id and not b.cancelled)
$$;

create or replace function public.project_spend(p_project uuid)
returns table (cost_head_id uuid, name text, system_key text, budget_paise bigint, spent_paise bigint, committed_paise bigint, over boolean)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
begin
  if v_firm is null or not public.can_view_spend(v_firm) or not public.can_view_project(p_project) then
    raise exception 'not_authorized';
  end if;
  return query
  select s.id, s.name, s.system_key, s.budget, s.spent,
         case when s.system_key = 'material' then public.project_committed(p_project) else 0::bigint end,
         s.budget is not null and s.spent > s.budget
  from (select h.id, h.name, h.system_key, h.position, b.amount_paise budget, public.head_spent(p_project, h.id) spent
        from public.cost_heads h
        left join public.project_budgets b on b.project_id = p_project and b.cost_head_id = h.id
        where h.firm_id = v_firm and h.active) s
  order by s.position, s.name;
end;
$$;

-- Schedule (Stage 2) and budget use: the worse of the two. Budget: red over 100 %, amber over 90 %.
create or replace function public.project_health(p_project_id uuid, p_today date default current_date)
returns text language plpgsql stable security definer set search_path = ''
as $$
declare
  v_target date;
  v_status public.project_status;
  v_budget bigint;
  v_firm uuid;
  v_overdue int;
  v_finish date;
  v_schedule text := 'green';
  v_spent bigint;
begin
  select target_date, status, budget_paise, firm_id into v_target, v_status, v_budget, v_firm
  from public.projects where id = p_project_id;
  if v_status = 'completed' then
    return 'green';
  end if;
  select count(*) filter (where status <> 'done' and planned_end < p_today), max(planned_end)
  into v_overdue, v_finish
  from public.activities
  where project_id = p_project_id and parent_id is null and status <> 'skipped';

  if v_target is not null and (v_target < p_today or v_finish > v_target + 7) then
    v_schedule := 'red';
  elsif v_overdue > 0 or (v_target is not null and v_finish > v_target) then
    v_schedule := 'amber';
  end if;
  if v_schedule = 'red' or coalesce(v_budget, 0) = 0 then
    return v_schedule;
  end if;

  select coalesce(sum(public.head_spent(p_project_id, h.id)), 0) into v_spent from public.cost_heads h where h.firm_id = v_firm;
  if v_spent > v_budget then
    return 'red';
  elsif v_spent * 10 > v_budget * 9 then
    return 'amber';
  end if;
  return v_schedule;
end;
$$;

-- Counts for the Home money card; each only when the caller may see it.
create or replace function public.money_alerts(p_firm uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_today date := public.ist_date(now());
  v_acc boolean := public.can_view_accounts(p_firm);
  v_out jsonb;
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  v_out := jsonb_build_object(
    'expenses_to_approve', case when public.has_permission(p_firm, 'approvals.approve') then
      (select count(*) from public.expenses where firm_id = p_firm and status = 'submitted' and submitted_by is distinct from auth.uid())
      else 0 end,
    'over_budget', case when public.can_view_spend(p_firm) then
      (select count(*) from public.project_budgets b join public.projects p on p.id = b.project_id
       where b.firm_id = p_firm and p.status = 'active' and public.can_view_project(p.id)
         and public.head_spent(b.project_id, b.cost_head_id) > b.amount_paise)
      else 0 end,
    'bills_due_7d', case when v_acc then
      (select count(*) from public.purchase_bills b where b.firm_id = p_firm and not b.cancelled
         and b.due_date between v_today and v_today + 7 and public.bill_outstanding(b.id) > 0)
      else 0 end,
    'bills_overdue', case when v_acc then
      (select count(*) from public.purchase_bills b where b.firm_id = p_firm and not b.cancelled
         and b.due_date < v_today and public.bill_outstanding(b.id) > 0)
      else 0 end,
    'missing_gst_bills', case when public.can_view_purchases(p_firm) then
      (select count(*) from public.missing_gst_bills(p_firm)) else 0 end,
    'payments_to_confirm', case when public.has_permission(p_firm, 'accounts.manage') then
      (select count(*) from public.payments where firm_id = p_firm and party = 'vendor' and status = 'pending_verification'
         and (marked_paid_by is distinct from auth.uid() or public.has_role(p_firm, '{admin}')))
      else 0 end,
    'invoices_overdue', 0);
  return v_out;
end;
$$;

grant execute on function public.project_spend(uuid) to authenticated;
grant execute on function public.money_alerts(uuid) to authenticated;
