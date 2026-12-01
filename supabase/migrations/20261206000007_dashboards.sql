-- Stage 6: role dashboards, computed on the server. One key per role the caller holds (owner = admin, pm,
-- site, accounts); an admin gets all four. Money figures need money.view or accounts.manage.

-- Pending-approval counts shared by the owner and PM sections. Internal.
create or replace function public.dashboard_approvals(p_firm uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'material_requests', (select count(*) from public.material_requests r where r.firm_id = p_firm and r.status = 'pending_approval'
                            and public.can_view_request(r.id)),
    'transport_requests', (select count(*) from public.transport_requests t where t.firm_id = p_firm and t.status = 'pending_approval'
                            and public.can_view_transport(t.id)),
    'expenses', (select count(*) from public.expenses e where e.firm_id = p_firm and e.status = 'submitted' and e.submitted_by is distinct from auth.uid()),
    'contractor_requests', (select count(*) from public.payments p where p.firm_id = p_firm and p.status = 'requested'))
$$;

-- A project row for the dashboards; spend only when the caller may see money. Internal.
create or replace function public.dashboard_project(p_id uuid, p_money boolean)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('id', p.id, 'name', p.name, 'health', public.project_health(p.id, public.ist_date(now())),
    'pct', public.project_progress(p.id),
    'budget_paise', case when p_money then p.budget_paise end,
    'spent_paise', case when p_money then (select coalesce(sum(public.head_spent(p.id, h.id)), 0) from public.cost_heads h where h.firm_id = p.firm_id) end)
  from public.projects p where p.id = p_id
$$;

create or replace function public.dashboard(p_firm uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_roles public.app_role[] := public.my_roles(p_firm);
  v_admin boolean;
  v_money boolean := public.can_view_accounts(p_firm);
  v_today date := public.ist_date(now());
  v_out jsonb := '{}';
  v_mine uuid[];
begin
  if v_roles is null then
    raise exception 'not_authorized';
  end if;
  v_admin := 'admin' = any (v_roles);
  select coalesce(array_agg(project_id), '{}') into v_mine from public.project_members pm
  join public.projects p on p.id = pm.project_id
  where pm.user_id = auth.uid() and p.firm_id = p_firm and p.status in ('planning', 'active', 'on_hold');

  if v_admin then
    v_out := v_out || jsonb_build_object('owner', jsonb_build_object(
      'projects', coalesce((select jsonb_agg(public.dashboard_project(p.id, v_money) order by
                              case public.project_health(p.id, v_today) when 'red' then 0 when 'amber' then 1 else 2 end, p.name)
                            from public.projects p where p.firm_id = p_firm and p.status in ('planning', 'active', 'on_hold')), '[]'::jsonb),
      'payments', case when v_money then jsonb_build_object(
          'vendor_due_7d_paise', (select coalesce(sum(public.bill_outstanding(b.id)), 0) from public.purchase_bills b
                                  where b.firm_id = p_firm and not b.cancelled and b.due_date <= v_today + 7),
          'client_balance_due_paise', (select coalesce(sum(public.invoice_balance(i.id)), 0) from public.sales_invoices i
                                       where i.firm_id = p_firm and i.status = 'issued' and i.kind = 'tax_invoice'),
          'to_confirm', (select count(*) from public.payments where firm_id = p_firm and status = 'pending_verification')) end,
      'expenses', jsonb_build_object(
          'month_paise', case when v_money then (select coalesce(sum(amount_paise), 0) from public.expenses
                                                 where firm_id = p_firm and status = 'approved' and spent_on >= date_trunc('month', v_today)::date) end,
          'to_approve', (select count(*) from public.expenses where firm_id = p_firm and status = 'submitted')),
      'approvals', public.dashboard_approvals(p_firm),
      'stock_low', (select count(*) from public.firm_stock(p_firm) s where s.low),
      'waiting_2d', coalesce((select jsonb_agg(w order by w ->> 'days' desc) from (
          select jsonb_build_object('kind', 'material', 'id', r.id, 'number', r.number,
                   'title', coalesce(r.remarks, public.location_name(r.project_id, r.store_id)),
                   'days', extract(day from now() - r.submitted_at)::int) w
          from public.material_requests r
          where r.firm_id = p_firm and r.status = 'pending_approval' and r.submitted_at < now() - interval '48 hours'
          union all
          select jsonb_build_object('kind', 'transport', 'id', t.id, 'number', t.number, 'title', t.title,
                   'days', extract(day from now() - t.submitted_at)::int)
          from public.transport_requests t
          where t.firm_id = p_firm and t.status = 'pending_approval' and t.submitted_at < now() - interval '48 hours') x), '[]'::jsonb)));
  end if;

  if v_admin or 'project_manager' = any (v_roles) then
    v_out := v_out || jsonb_build_object('pm', jsonb_build_object(
      'projects', coalesce((select jsonb_agg(public.dashboard_project(x, v_money)) from unnest(v_mine) x), '[]'::jsonb),
      'slipping', coalesce((select jsonb_agg(s) from (
          select jsonb_build_object('project_id', a.project_id, 'project', p.name, 'activity_id', a.id, 'code', a.code, 'name', a.name,
                                    'planned_end', a.planned_end, 'days_late', v_today - a.planned_end) s
          from public.activities a join public.projects p on p.id = a.project_id
          where a.project_id = any (v_mine) and a.parent_id is null and a.status not in ('done', 'skipped') and a.planned_end < v_today
          order by v_today - a.planned_end desc, a.position limit 10) q), '[]'::jsonb),
      'approvals', public.dashboard_approvals(p_firm)));
  end if;

  if v_admin or 'site_engineer' = any (v_roles) then
    v_out := v_out || jsonb_build_object('site', jsonb_build_object(
      'today_plan', coalesce((select jsonb_agg(jsonb_build_object('project_id', w.project_id, 'project', p.name,
                                  'name', coalesce(wk.name, c.name, w.chowk_trade || ' × ' || w.chowk_count),
                                  'kind', case when wk.id is not null then 'worker' when c.id is not null then 'contractor' else 'chowk' end)
                                order by p.name, coalesce(wk.name, c.name, w.chowk_trade))
                              from public.work_plans w join public.projects p on p.id = w.project_id
                              left join public.workers wk on wk.id = w.worker_id left join public.contractors c on c.id = w.contractor_id
                              where w.project_id = any (v_mine) and w.date = v_today), '[]'::jsonb),
      'attendance', jsonb_build_object(
          'planned', coalesce((select sum((public.dpr_sections(x, v_today) -> 'manpower' ->> 'planned')::int) from unnest(v_mine) x), 0),
          'present', coalesce((select sum((public.dpr_sections(x, v_today) -> 'manpower' ->> 'present')::int) from unnest(v_mine) x), 0)),
      'open_issues', coalesce((select jsonb_agg(jsonb_build_object('project_id', i.project_id, 'project', p.name, 'id', i.id, 'title', i.title,
                                   'days_open', v_today - public.ist_date(i.created_at)) order by i.created_at)
                               from public.issues i join public.projects p on p.id = i.project_id
                               where i.project_id = any (v_mine) and i.status <> 'closed'), '[]'::jsonb)));
  end if;

  if v_admin or 'accountant' = any (v_roles) then
    v_out := v_out || jsonb_build_object('accounts', jsonb_build_object(
      'dues', case when v_money then jsonb_build_object(
          'vendor_outstanding_paise', (select coalesce(sum(public.bill_outstanding(b.id)), 0) from public.purchase_bills b
                                       where b.firm_id = p_firm and not b.cancelled),
          'vendor_overdue_paise', (select coalesce(sum(public.bill_outstanding(b.id)), 0) from public.purchase_bills b
                                   where b.firm_id = p_firm and not b.cancelled and b.due_date < v_today),
          'client_balance_due_paise', (select coalesce(sum(public.invoice_balance(i.id)), 0) from public.sales_invoices i
                                       where i.firm_id = p_firm and i.status = 'issued' and i.kind = 'tax_invoice')) end,
      'unverified', jsonb_build_object(
          'vendor', (select count(*) from public.payments where firm_id = p_firm and party = 'vendor' and status = 'pending_verification'),
          'labour', (select count(*) from public.payments where firm_id = p_firm and party <> 'vendor' and status = 'pending_verification')),
      'bills_missing', jsonb_build_object(
          'gst_missing', (select count(*) from public.purchase_orders o join public.material_requests mr on mr.id = o.request_id
                          where o.firm_id = p_firm and o.status = 'received' and mr.bill_type = 'gst'
                            and mr.delivered_at < now() - interval '24 hours'
                            and not exists (select 1 from public.purchase_bills b where b.po_id = o.id and not b.cancelled)
                            and exists (select 1 from public.goods_receipt_lines gl join public.goods_receipts g on g.id = gl.grn_id
                                        where g.po_id = o.id and gl.received_qty > 0)),
          'bill_pending_requests', (select count(*) from public.material_requests where firm_id = p_firm and status = 'delivered_bill_pending'))));
  end if;
  return v_out;
end;
$$;

grant execute on function public.dashboard(uuid) to authenticated;
