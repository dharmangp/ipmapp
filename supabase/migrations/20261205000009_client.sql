-- Stage 5: client billing. Milestones (locked once invoiced), receipts allocated to tax invoices, the
-- client balance, and overdue invoices on Home.

-- p_rows = [{id?, name, amount_paise, due_date?, activity_id?}] in display order. Rows without an invoice are
-- replaced; an invoiced milestone must be sent back unchanged.
create or replace function public.set_billing_milestones(p_project uuid, p_rows jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  r jsonb;
  v_pos int := 0;
  v_id uuid;
  v_name text;
  v_amount bigint;
  v_due date;
  v_act uuid;
  m public.billing_milestones;
  v_keep uuid[] := '{}';
begin
  if v_firm is null or not public.can_view_project(p_project)
     or not (public.has_permission(v_firm, 'budgets.manage') or public.has_permission(v_firm, 'accounts.manage')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if jsonb_typeof(coalesce(p_rows, '[]')) <> 'array' then
    raise exception 'invalid_input';
  end if;
  for r in select value from jsonb_array_elements(coalesce(p_rows, '[]')) loop
    v_pos := v_pos + 1;
    v_id := public.try_uuid(r ->> 'id');
    v_name := trim(coalesce(r ->> 'name', ''));
    begin
      v_amount := (r ->> 'amount_paise')::bigint;
      v_due := (r ->> 'due_date')::date;
      v_act := public.try_uuid(r ->> 'activity_id');
    exception when others then
      raise exception 'invalid_input';
    end;
    if char_length(v_name) not between 1 and 120 or v_amount is null or v_amount <= 0
       or (v_act is not null and not exists (select 1 from public.activities where id = v_act and project_id = p_project)) then
      raise exception 'invalid_input';
    end if;
    if v_id is not null then
      select * into m from public.billing_milestones where id = v_id and project_id = p_project;
      if m.id is null then
        raise exception 'invalid_input';
      end if;
      if m.invoice_id is not null and (m.name <> v_name or m.amount_paise <> v_amount) then
        raise exception 'invoice_locked';
      end if;
      update public.billing_milestones set position = v_pos, name = v_name, amount_paise = v_amount, due_date = v_due, activity_id = v_act
      where id = v_id;
    else
      insert into public.billing_milestones (firm_id, project_id, position, name, amount_paise, due_date, activity_id)
      values (v_firm, p_project, v_pos, v_name, v_amount, v_due, v_act)
      returning id into v_id;
    end if;
    v_keep := v_keep || v_id;
  end loop;
  if exists (select 1 from public.billing_milestones where project_id = p_project and invoice_id is not null and not id = any (v_keep)) then
    raise exception 'invoice_locked';
  end if;
  delete from public.billing_milestones where project_id = p_project and invoice_id is null and not id = any (v_keep);
end;
$$;

-- Issued tax invoice: total − issued credit notes − allocations of receipts that are not cancelled.
create or replace function public.invoice_balance(p_invoice uuid)
returns bigint language sql stable security definer set search_path = ''
as $$
  select case when i.status = 'issued' and i.kind = 'tax_invoice'
    then i.total_paise
         - coalesce((select sum(c.total_paise) from public.sales_invoices c where c.original_invoice_id = i.id and c.status = 'issued'), 0)
         - coalesce((select sum(a.amount_paise) from public.receipt_allocations a join public.client_receipts r on r.id = a.receipt_id
                     where a.invoice_id = i.id and not r.cancelled), 0)
    else 0 end::bigint
  from public.sales_invoices i where i.id = p_invoice
$$;

-- p keys: id (app-made), project_id, received_on, amount_paise, mode, reference, note, allocations {invoice_id: amount}.
create or replace function public.record_receipt(p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_project uuid := public.try_uuid(v ->> 'project_id');
  v_firm uuid := public.project_firm(public.try_uuid(v ->> 'project_id'));
  v_on date;
  v_amount bigint;
  v_mode public.pay_mode;
  v_map jsonb := coalesce(v -> 'allocations', '{}');
  r record;
  v_inv public.sales_invoices;
  v_amt bigint;
  v_sum bigint := 0;
begin
  if v_firm is null or v_id is null then
    raise exception 'invalid_input';
  end if;
  if not public.has_permission(v_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  if exists (select 1 from public.client_receipts where id = v_id) then
    if not exists (select 1 from public.client_receipts where id = v_id and firm_id = v_firm) then
      raise exception 'invalid_input';
    end if;
    return v_id;
  end if;
  perform public.assert_firm_writable(v_firm, false);
  begin
    v_on := (v ->> 'received_on')::date;
    v_amount := (v ->> 'amount_paise')::bigint;
    v_mode := (v ->> 'mode')::public.pay_mode;
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_on is null or v_amount is null or v_amount <= 0 or v_mode is null or jsonb_typeof(v_map) <> 'object' then
    raise exception 'invalid_input';
  end if;
  if v_on > public.ist_date(now()) then
    raise exception 'invalid_time';
  end if;
  for r in select key, value from jsonb_each_text(v_map) loop
    select * into v_inv from public.sales_invoices where id = public.try_uuid(r.key) for update;
    begin
      v_amt := r.value::bigint;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_inv.id is null or v_inv.project_id <> v_project or v_inv.kind <> 'tax_invoice' or v_inv.status <> 'issued'
       or v_amt is null or v_amt <= 0 then
      raise exception 'invalid_input';
    end if;
    if v_amt > public.invoice_balance(v_inv.id) then
      raise exception 'over_allocated';
    end if;
    v_sum := v_sum + v_amt;
  end loop;
  if v_sum > v_amount then
    raise exception 'over_allocated';
  end if;
  insert into public.client_receipts (id, firm_id, project_id, number, fy, received_on, amount_paise, mode, reference, note, created_by)
  values (v_id, v_firm, v_project, public.next_doc_no(v_firm, 'RC', public.fy_of(v_on)), public.fy_of(v_on), v_on, v_amount, v_mode,
          nullif(trim(coalesce(v ->> 'reference', '')), ''), nullif(trim(coalesce(v ->> 'note', '')), ''), auth.uid());
  insert into public.receipt_allocations (receipt_id, invoice_id, firm_id, amount_paise)
  select v_id, public.try_uuid(key), v_firm, value::bigint from jsonb_each_text(v_map);
  return v_id;
end;
$$;

create or replace function public.cancel_receipt(p_receipt uuid, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.client_receipts;
begin
  select * into r from public.client_receipts where id = p_receipt for update;
  if r.id is null or not public.has_permission(r.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(r.firm_id, false);
  if r.cancelled then
    raise exception 'invalid_state';
  end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'invalid_input';
  end if;
  update public.client_receipts set cancelled = true, cancel_reason = trim(p_reason) where id = r.id;
end;
$$;

create or replace function public.client_summary(p_project uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  v_invoiced bigint;
  v_received bigint;
  v_allocated bigint;
  v_balance bigint;
begin
  if v_firm is null or not public.can_view_accounts(v_firm) then
    raise exception 'not_authorized';
  end if;
  select coalesce(sum(case kind when 'tax_invoice' then total_paise when 'credit_note' then -total_paise else 0 end), 0)
  into v_invoiced from public.sales_invoices where project_id = p_project and status = 'issued';
  select coalesce(sum(amount_paise), 0) into v_received from public.client_receipts where project_id = p_project and not cancelled;
  select coalesce(sum(a.amount_paise), 0) into v_allocated
  from public.receipt_allocations a join public.client_receipts r on r.id = a.receipt_id
  where r.project_id = p_project and not r.cancelled;
  select coalesce(sum(public.invoice_balance(id)), 0) into v_balance
  from public.sales_invoices where project_id = p_project and status = 'issued' and kind = 'tax_invoice';
  return jsonb_build_object(
    'contract_paise', coalesce((select sum(amount_paise) from public.billing_milestones where project_id = p_project), 0),
    'invoiced_paise', v_invoiced,
    'received_paise', v_received,
    'balance_due_paise', v_balance,
    'unallocated_paise', v_received - v_allocated,
    'milestones', coalesce((select jsonb_agg(jsonb_build_object(
        'id', m.id, 'position', m.position, 'name', m.name, 'amount_paise', m.amount_paise, 'due_date', m.due_date,
        'activity_id', m.activity_id, 'invoice_id', m.invoice_id,
        'invoice_number', (select number from public.sales_invoices where id = m.invoice_id),
        'invoiced', m.invoice_id is not null,
        'paid', m.invoice_id is not null and public.invoice_balance(m.invoice_id) = 0) order by m.position)
      from public.billing_milestones m where m.project_id = p_project), '[]'::jsonb),
    'receipts', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'number', r.number, 'received_on', r.received_on, 'amount_paise', r.amount_paise, 'mode', r.mode,
        'reference', r.reference, 'cancelled', r.cancelled,
        'allocations', coalesce((select jsonb_agg(jsonb_build_object('invoice_id', a.invoice_id, 'invoice_number', i.number,
                                                                     'amount_paise', a.amount_paise))
                                 from public.receipt_allocations a join public.sales_invoices i on i.id = a.invoice_id
                                 where a.receipt_id = r.id), '[]'::jsonb)) order by r.received_on desc, r.number desc)
      from public.client_receipts r where r.project_id = p_project), '[]'::jsonb));
end;
$$;

create or replace function public.money_alerts(p_firm uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_today date := public.ist_date(now());
  v_acc boolean := public.can_view_accounts(p_firm);
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return jsonb_build_object(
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
    'invoices_overdue', case when v_acc then
      (select count(*) from public.sales_invoices i where i.firm_id = p_firm and i.status = 'issued' and i.kind = 'tax_invoice'
         and i.due_date < v_today and public.invoice_balance(i.id) > 0)
      else 0 end);
end;
$$;

grant execute on function public.set_billing_milestones(uuid, jsonb) to authenticated;
grant execute on function public.record_receipt(jsonb) to authenticated;
grant execute on function public.cancel_receipt(uuid, text) to authenticated;
grant execute on function public.client_summary(uuid) to authenticated;
