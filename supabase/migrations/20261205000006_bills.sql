-- Stage 5: purchase bills, vendor payments with allocations, the payment queue, ageing, vendor settlements
-- and GST purchases with no bill. Vendor payments use the Stage 4 payments table and status flow.

create or replace function public.gst_rate_ok(p_rate numeric)
returns boolean language sql immutable set search_path = ''
as $$ select p_rate in (0, 0.25, 3, 5, 12, 18, 28, 40) $$;

-- True when the date is on or before the vendor's latest settlement. Internal.
create or replace function public.vendor_period_locked(p_vendor uuid, p_date date)
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.vendor_settlements where vendor_id = p_vendor and up_to >= p_date) $$;

-- Which permission manages a payment: vendor payments are accounts, the rest payroll. Internal.
create or replace function public.payment_manage_key(p_party public.payment_party)
returns text language sql immutable set search_path = ''
as $$ select case when p_party = 'vendor' then 'accounts.manage' else 'payroll.manage' end $$;

create or replace function public.bill_outstanding(p_bill uuid)
returns bigint language sql stable security definer set search_path = ''
as $$
  select b.total_paise - coalesce((select sum(a.amount_paise) from public.vendor_payment_allocations a
                                   join public.payments p on p.id = a.payment_id
                                   where a.bill_id = b.id and p.status <> 'rejected'), 0)
  from public.purchase_bills b where b.id = p_bill
$$;

-- p keys: id (app-made), vendor_id, po_id?, project_id?, cost_head_id, bill_no, bill_date, bill_type (gst|non_gst),
-- photo_paths, lines [{po_line_id?, description, qty, rate_paise, gst_rate}]. A retried call returns the id.
create or replace function public.record_purchase_bill(p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_vendor public.vendors;
  v_po public.purchase_orders;
  v_project uuid;
  v_head uuid := public.try_uuid(v ->> 'cost_head_id');
  v_no text := trim(coalesce(v ->> 'bill_no', ''));
  v_date date;
  v_type public.bill_type;
  v_photos text[];
  v_path text;
  l jsonb;
  v_pos int := 0;
  v_qty numeric;
  v_rate bigint;
  v_gst numeric;
  v_po_line public.purchase_order_lines;
  v_taxable bigint;
  v_tax bigint;
  v_mismatch boolean := false;
begin
  select * into v_vendor from public.vendors where id = public.try_uuid(v ->> 'vendor_id');
  if v_vendor.id is null or v_id is null then
    raise exception 'invalid_input';
  end if;
  if not (public.has_permission(v_vendor.firm_id, 'accounts.manage') or public.has_permission(v_vendor.firm_id, 'materials.buy')) then
    raise exception 'not_authorized';
  end if;
  if exists (select 1 from public.purchase_bills where id = v_id) then
    if not exists (select 1 from public.purchase_bills where id = v_id and firm_id = v_vendor.firm_id) then
      raise exception 'invalid_input';
    end if;
    return v_id;
  end if;
  perform public.assert_firm_writable(v_vendor.firm_id, false);
  begin
    v_date := (v ->> 'bill_date')::date;
    v_type := (v ->> 'bill_type')::public.bill_type;
    v_photos := coalesce(array(select jsonb_array_elements_text(coalesce(v -> 'photo_paths', '[]'::jsonb))), '{}');
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_date is null or v_type is null or v_type = 'none' or char_length(v_no) not between 1 and 40
     or not exists (select 1 from public.cost_heads where id = v_head and firm_id = v_vendor.firm_id)
     or jsonb_typeof(v -> 'lines') <> 'array' or jsonb_array_length(v -> 'lines') = 0 then
    raise exception 'invalid_input';
  end if;
  if v_date > public.ist_date(now()) then
    raise exception 'invalid_time';
  end if;
  if public.try_uuid(v ->> 'po_id') is not null then
    select * into v_po from public.purchase_orders where id = public.try_uuid(v ->> 'po_id');
    if v_po.id is null or v_po.vendor_id <> v_vendor.id or v_po.status = 'cancelled' then
      raise exception 'invalid_input';
    end if;
    v_project := v_po.project_id;
  else
    v_project := public.try_uuid(v ->> 'project_id');
    if v_project is not null and public.project_firm(v_project) is distinct from v_vendor.firm_id then
      raise exception 'invalid_input';
    end if;
  end if;
  foreach v_path in array v_photos loop
    if v_path not like v_vendor.firm_id::text || '/bills/' || v_id::text || '/%'
       or not exists (select 1 from storage.objects where bucket_id = 'project-files' and name = v_path) then
      raise exception 'invalid_input';
    end if;
  end loop;
  if exists (select 1 from public.purchase_bills where vendor_id = v_vendor.id and lower(bill_no) = lower(v_no)) then
    raise exception 'duplicate_bill';
  end if;
  if public.vendor_period_locked(v_vendor.id, v_date) then
    raise exception 'period_settled';
  end if;

  insert into public.purchase_bills (id, firm_id, vendor_id, po_id, project_id, cost_head_id, bill_no, bill_date, due_date, bill_type,
                                     vendor_gstin, photo_paths, created_by)
  values (v_id, v_vendor.firm_id, v_vendor.id, v_po.id, v_project, v_head, v_no, v_date, v_date + v_vendor.credit_days, v_type,
          v_vendor.gstin, v_photos, auth.uid());

  for l in select value from jsonb_array_elements(v -> 'lines') loop
    v_pos := v_pos + 1;
    begin
      v_qty := (l ->> 'qty')::numeric;
      v_rate := (l ->> 'rate_paise')::bigint;
      v_gst := coalesce((l ->> 'gst_rate')::numeric, 0);
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_qty is null or v_qty <= 0 or v_rate is null or v_rate < 0 or not public.gst_rate_ok(v_gst)
       or char_length(trim(coalesce(l ->> 'description', ''))) not between 1 and 300 then
      raise exception 'invalid_input';
    end if;
    v_po_line := null;
    if public.try_uuid(l ->> 'po_line_id') is not null then
      select * into v_po_line from public.purchase_order_lines where id = public.try_uuid(l ->> 'po_line_id');
      if v_po_line.id is null or v_po_line.po_id is distinct from v_po.id then
        raise exception 'invalid_input';
      end if;
      if v_po_line.rate_paise <> v_rate then
        v_mismatch := true;
      end if;
    end if;
    if v_type = 'non_gst' then
      v_gst := 0;
    end if;
    v_taxable := round(v_qty * v_rate);
    v_tax := round(v_taxable * v_gst / 100);
    insert into public.purchase_bill_lines (firm_id, bill_id, position, po_line_id, description, qty, rate_paise, gst_rate,
                                            taxable_paise, gst_paise)
    values (v_vendor.firm_id, v_id, v_pos, v_po_line.id, trim(l ->> 'description'), v_qty, v_rate, v_gst, v_taxable, v_tax);
  end loop;

  update public.purchase_bills b
  set taxable_paise = s.taxable, gst_paise = s.tax, total_paise = s.taxable + s.tax, rate_mismatch = v_mismatch
  from (select sum(taxable_paise)::bigint taxable, sum(gst_paise)::bigint tax from public.purchase_bill_lines where bill_id = v_id) s
  where b.id = v_id;
  update public.purchase_bills
  set over_budget = project_id is not null and public.head_over_budget(project_id, cost_head_id, 0)
  where id = v_id;
  return v_id;
end;
$$;

create or replace function public.cancel_purchase_bill(p_bill uuid, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  b public.purchase_bills;
begin
  select * into b from public.purchase_bills where id = p_bill for update;
  if b.id is null or not public.has_permission(b.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(b.firm_id, false);
  if b.cancelled or exists (select 1 from public.vendor_payment_allocations a join public.payments p on p.id = a.payment_id
                            where a.bill_id = b.id and p.status <> 'rejected') then
    raise exception 'invalid_state';
  end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'invalid_input';
  end if;
  if public.vendor_period_locked(b.vendor_id, b.bill_date) then
    raise exception 'period_settled';
  end if;
  update public.purchase_bills set cancelled = true, cancel_reason = trim(p_reason) where id = b.id;
end;
$$;

-- p_allocations = {bill_id: amount_paise}. Each amount ≤ the bill's outstanding, and the sum ≤ p_amount; the
-- rest is an advance. The payment starts pending and follows the Stage 4 flow.
create or replace function public.create_vendor_payment(p_vendor uuid, p_amount bigint, p_allocations jsonb, p_project uuid, p_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid;
  v_map jsonb := coalesce(p_allocations, '{}');
  r record;
  v_bill public.purchase_bills;
  v_amt bigint;
  v_sum bigint := 0;
  v_id uuid;
begin
  select firm_id into v_firm from public.vendors where id = p_vendor;
  if v_firm is null or not public.has_permission(v_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if p_amount is null or p_amount <= 0 or jsonb_typeof(v_map) <> 'object'
     or (p_project is not null and public.project_firm(p_project) is distinct from v_firm) then
    raise exception 'invalid_input';
  end if;
  if public.vendor_period_locked(p_vendor, public.ist_date(now())) then
    raise exception 'period_settled';
  end if;
  for r in select key, value from jsonb_each_text(v_map) loop
    select * into v_bill from public.purchase_bills where id = public.try_uuid(r.key) for update;
    begin
      v_amt := r.value::bigint;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_bill.id is null or v_bill.vendor_id <> p_vendor or v_bill.cancelled or v_amt is null or v_amt <= 0 then
      raise exception 'invalid_input';
    end if;
    if v_amt > public.bill_outstanding(v_bill.id) then
      raise exception 'over_allocated';
    end if;
    v_sum := v_sum + v_amt;
  end loop;
  if v_sum > p_amount then
    raise exception 'over_allocated';
  end if;
  insert into public.payments (firm_id, party, vendor_id, project_id, kind, status, amount_paise, note, created_by)
  values (v_firm, 'vendor', p_vendor, p_project, case when v_sum = 0 then 'vendor_advance'::public.payment_kind else 'vendor_bill' end,
          'pending', p_amount, nullif(trim(coalesce(p_note, '')), ''), auth.uid())
  returning id into v_id;
  insert into public.vendor_payment_allocations (payment_id, bill_id, firm_id, amount_paise)
  select v_id, public.try_uuid(key), v_firm, value::bigint from jsonb_each_text(v_map);
  return v_id;
end;
$$;

create or replace function public.mark_payment_paid(p_payment uuid, p_paid_on date, p_mode public.pay_mode, p_reference text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  p public.payments;
begin
  select * into p from public.payments where id = p_payment for update;
  if p.id is null or not public.has_permission(p.firm_id, public.payment_manage_key(p.party)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p.firm_id, false);
  if p.status <> 'pending' then
    raise exception 'invalid_state';
  end if;
  if p_paid_on is null or p_mode is null then
    raise exception 'invalid_input';
  end if;
  if (p.party = 'vendor' and public.vendor_period_locked(p.vendor_id, p_paid_on))
     or (p.party in ('worker', 'contractor') and public.is_period_locked(p.worker_id, p.contractor_id, p_paid_on))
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
  if p.id is null or not public.has_permission(p.firm_id, public.payment_manage_key(p.party))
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

create or replace function public.reject_payment(p_payment uuid, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  p public.payments;
begin
  select * into p from public.payments where id = p_payment for update;
  if p.id is null or not public.has_permission(p.firm_id, public.payment_manage_key(p.party))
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
  delete from public.vendor_payment_allocations where payment_id = p.id;
end;
$$;

-- Labour payments only (the Labour tab). Same as Stage 4, without vendor rows.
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
  where p.firm_id = p_firm and p.party <> 'vendor'
    and (v_pay or public.is_person_self(p.worker_id, p.contractor_id) or (v_approve and p.status = 'requested'))
    and case p_filter
      when 'to_approve' then p.status = 'requested'
      when 'to_pay' then p.status = 'pending'
      when 'to_confirm' then p.status = 'pending_verification'
      else true end
  order by p.created_at desc;
end;
$$;

-- Filters: all, to_pay, to_confirm. Newest first; each row carries its allocations.
create or replace function public.list_vendor_payments(p_firm uuid, p_filter text)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_accounts(p_firm) then
    raise exception 'not_authorized';
  end if;
  if p_filter is null or p_filter not in ('to_pay', 'to_confirm', 'all') then
    raise exception 'invalid_input';
  end if;
  return query
  select to_jsonb(p) || jsonb_build_object(
    'party_name', v.name, 'project_name', (select name from public.projects where id = p.project_id),
    'marked_by_me', p.marked_paid_by = auth.uid(),
    'allocations', coalesce((select jsonb_agg(jsonb_build_object('bill_id', a.bill_id, 'bill_no', b.bill_no, 'amount_paise', a.amount_paise))
                             from public.vendor_payment_allocations a join public.purchase_bills b on b.id = a.bill_id
                             where a.payment_id = p.id), '[]'::jsonb))
  from public.payments p join public.vendors v on v.id = p.vendor_id
  where p.firm_id = p_firm and p.party = 'vendor'
    and case p_filter when 'to_pay' then p.status = 'pending' when 'to_confirm' then p.status = 'pending_verification' else true end
  order by p.created_at desc;
end;
$$;

create or replace function public.vendor_payment_queue(p_firm uuid)
returns table (bill_id uuid, vendor_id uuid, vendor_name text, bill_no text, bill_date date, due_date date, days_overdue int,
               outstanding_paise bigint, project_name text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_accounts(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select q.id, q.vendor_id, q.vendor_name, q.bill_no, q.bill_date, q.due_date, greatest(public.ist_date(now()) - q.due_date, 0),
         q.outstanding, q.project_name
  from (select b.id, b.vendor_id, v.name vendor_name, b.bill_no, b.bill_date, b.due_date, public.bill_outstanding(b.id) outstanding,
               (select name from public.projects where id = b.project_id) project_name
        from public.purchase_bills b join public.vendors v on v.id = b.vendor_id
        where b.firm_id = p_firm and not b.cancelled) q
  where q.outstanding > 0
  order by q.due_date, q.bill_date;
end;
$$;

-- Unallocated amounts of a vendor's payments that weren't rejected. Internal.
create or replace function public.vendor_advance(p_vendor uuid)
returns bigint language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(p.amount_paise - coalesce((select sum(a.amount_paise) from public.vendor_payment_allocations a
                                                 where a.payment_id = p.id), 0)), 0)::bigint
  from public.payments p where p.vendor_id = p_vendor and p.party = 'vendor' and p.status <> 'rejected'
$$;

create or replace function public.vendor_ageing(p_firm uuid)
returns table (vendor_id uuid, vendor_name text, not_due bigint, d1_30 bigint, d31_60 bigint, d61_90 bigint, d90_plus bigint,
               advance_paise bigint, outstanding_paise bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_today date := public.ist_date(now());
begin
  if not public.can_view_accounts(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select v.id, v.name,
    coalesce(sum(o.amt) filter (where v_today <= o.due_date), 0)::bigint,
    coalesce(sum(o.amt) filter (where v_today - o.due_date between 1 and 30), 0)::bigint,
    coalesce(sum(o.amt) filter (where v_today - o.due_date between 31 and 60), 0)::bigint,
    coalesce(sum(o.amt) filter (where v_today - o.due_date between 61 and 90), 0)::bigint,
    coalesce(sum(o.amt) filter (where v_today - o.due_date > 90), 0)::bigint,
    public.vendor_advance(v.id),
    coalesce(sum(o.amt), 0)::bigint
  from public.vendors v
  left join lateral (select b.due_date, public.bill_outstanding(b.id) amt from public.purchase_bills b
                     where b.vendor_id = v.id and not b.cancelled) o on o.amt > 0
  where v.firm_id = p_firm
  group by v.id, v.name
  having coalesce(sum(o.amt), 0) > 0 or public.vendor_advance(v.id) > 0
  order by v.name;
end;
$$;

-- Settle a vendor up to a date: records the balance (outstanding − advance) and locks the period.
-- Writing the balance off is admin only and needs a reason.
create or replace function public.settle_vendor(p_vendor uuid, p_up_to date, p_write_off boolean, p_reason text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid;
  v_balance bigint;
  v_id uuid;
begin
  select firm_id into v_firm from public.vendors where id = p_vendor for update;
  if v_firm is null or not public.has_permission(v_firm, 'accounts.manage')
     or (coalesce(p_write_off, false) and not public.has_role(v_firm, '{admin}')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if p_up_to is null or p_up_to > public.ist_date(now())
     or (coalesce(p_write_off, false) and char_length(trim(coalesce(p_reason, ''))) = 0) then
    raise exception 'invalid_input';
  end if;
  v_balance := coalesce((select sum(public.bill_outstanding(id)) from public.purchase_bills
                         where vendor_id = p_vendor and not cancelled and bill_date <= p_up_to), 0)
             - public.vendor_advance(p_vendor);
  insert into public.vendor_settlements (firm_id, vendor_id, up_to, balance_paise, written_off, reason, created_by)
  values (v_firm, p_vendor, p_up_to, v_balance, coalesce(p_write_off, false), nullif(trim(coalesce(p_reason, '')), ''), auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- POs whose request says GST, delivered more than 24 h ago, with no live bill.
create or replace function public.missing_gst_bills(p_firm uuid)
returns table (po_id uuid, po_number int, vendor_name text, request_number int, delivered_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_purchases(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select o.id, o.number, v.name, mr.number, mr.delivered_at
  from public.purchase_orders o
  join public.material_requests mr on mr.id = o.request_id
  join public.vendors v on v.id = o.vendor_id
  where o.firm_id = p_firm and o.status = 'received' and mr.bill_type = 'gst' and mr.delivered_at < now() - interval '24 hours'
    and not exists (select 1 from public.purchase_bills b where b.po_id = o.id and not b.cancelled)
  order by mr.delivered_at;
end;
$$;

create or replace function public.list_vendors(p_firm uuid)
returns table (id uuid, name text, phone text, gstin text, state_code text, credit_days int, rating smallint, active boolean,
               outstanding_paise bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_acc boolean := public.can_view_accounts(p_firm);
begin
  if not public.is_core_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select v.id, v.name, v.phone, v.gstin, v.state_code, v.credit_days, v.rating, v.active,
         case when v_acc then coalesce((select sum(public.bill_outstanding(b.id)) from public.purchase_bills b
                                        where b.vendor_id = v.id and not b.cancelled), 0)::bigint end
  from public.vendors v where v.firm_id = p_firm order by lower(v.name);
end;
$$;

grant execute on function public.gst_rate_ok(numeric) to authenticated;
grant execute on function public.bill_outstanding(uuid) to authenticated;
grant execute on function public.record_purchase_bill(jsonb) to authenticated;
grant execute on function public.cancel_purchase_bill(uuid, text) to authenticated;
grant execute on function public.create_vendor_payment(uuid, bigint, jsonb, uuid, text) to authenticated;
grant execute on function public.list_vendor_payments(uuid, text) to authenticated;
grant execute on function public.vendor_payment_queue(uuid) to authenticated;
grant execute on function public.vendor_ageing(uuid) to authenticated;
grant execute on function public.settle_vendor(uuid, date, boolean, text) to authenticated;
grant execute on function public.missing_gst_bills(uuid) to authenticated;
