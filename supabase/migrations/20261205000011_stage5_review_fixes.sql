-- Stage 5 review fixes. Partial vendor updates; cancelled bill numbers reusable; POs with nothing received
-- not flagged; a milestone billed by one tax invoice only (proformas don't link it, a full credit note releases
-- it); credit notes lock the original invoice; invoices keep a firm snapshot from issue; advances and receipts
-- can be applied later; balance helpers internal; firm-row counters no longer block deliveries.

alter table public.sales_invoices add column firm_snapshot jsonb;

drop index public.purchase_bills_vendor_no_idx;
create unique index purchase_bills_vendor_no_idx on public.purchase_bills (vendor_id, lower(bill_no)) where not cancelled;

revoke execute on function public.bill_outstanding(uuid) from authenticated;
revoke execute on function public.invoice_balance(uuid) from authenticated;

create or replace function public.next_doc_number(p_firm uuid, p_table text)
returns int language plpgsql security definer set search_path = ''
as $$
begin
  perform 1 from public.firms where id = p_firm for no key update;
  if p_table = 'purchase_orders' then
    return coalesce((select max(number) from public.purchase_orders where firm_id = p_firm), 0) + 1;
  elsif p_table = 'goods_receipts' then
    return coalesce((select max(number) from public.goods_receipts where firm_id = p_firm), 0) + 1;
  end if;
  raise exception 'invalid_input';
end;
$$;

create or replace function public.next_request_number(p_firm_id uuid)
returns int language plpgsql security definer set search_path = ''
as $$
begin
  perform 1 from public.firms where id = p_firm_id for no key update;
  return coalesce((select max(number) from public.material_requests where firm_id = p_firm_id), 0) + 1;
end;
$$;

create or replace function public.upsert_vendor(p_firm_id uuid, p_vendor jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_vendor, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_phone text := nullif(trim(coalesce(v ->> 'phone', '')), '');
  v_gstin text := nullif(upper(trim(coalesce(v ->> 'gstin', ''))), '');
  v_state text := nullif(trim(coalesce(v ->> 'state_code', '')), '');
  v_credit int;
  v_rating smallint;
  v_active boolean;
begin
  if not (public.has_permission(p_firm_id, 'materials.buy') or public.has_permission(p_firm_id, 'catalog.manage')
          or public.has_permission(p_firm_id, 'accounts.manage')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  begin
    v_credit := coalesce((v ->> 'credit_days')::int, 0);
    v_rating := (v ->> 'rating')::smallint;
    v_active := coalesce((v ->> 'active')::boolean, true);
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_name) not between 2 and 120 or v_credit not between 0 and 365
     or (v_rating is not null and v_rating not between 1 and 5)
     or (v_state is not null and v_state !~ '^[0-9]{2}$') then
    raise exception 'invalid_input';
  end if;
  if v_gstin is not null and not public.is_valid_gstin(v_gstin) then
    raise exception 'invalid_gstin';
  end if;
  if v_gstin is not null and v_state is null then
    v_state := left(v_gstin, 2);
  end if;
  if v_phone is not null then
    v_phone := public.normalize_in_phone(v_phone);
  end if;
  if exists (select 1 from public.vendors where firm_id = p_firm_id and lower(name) = lower(v_name) and id is distinct from v_id) then
    raise exception 'invalid_input';
  end if;

  if v_id is null then
    insert into public.vendors (firm_id, name, phone, gstin, contact_name, email, address, state_code, credit_days, rating, active, notes)
    values (p_firm_id, v_name, v_phone, v_gstin, nullif(trim(coalesce(v ->> 'contact_name', '')), ''),
            nullif(trim(coalesce(v ->> 'email', '')), ''), nullif(trim(coalesce(v ->> 'address', '')), ''), v_state,
            v_credit, v_rating, v_active, nullif(trim(coalesce(v ->> 'notes', '')), ''))
    returning id into v_id;
  else
    update public.vendors set
      name = v_name,
      phone = case when v ? 'phone' then v_phone else phone end,
      gstin = case when v ? 'gstin' then v_gstin else gstin end,
      contact_name = case when v ? 'contact_name' then nullif(trim(coalesce(v ->> 'contact_name', '')), '') else contact_name end,
      email = case when v ? 'email' then nullif(trim(coalesce(v ->> 'email', '')), '') else email end,
      address = case when v ? 'address' then nullif(trim(coalesce(v ->> 'address', '')), '') else address end,
      state_code = case when v ? 'state_code' or v ? 'gstin' then v_state else state_code end,
      credit_days = case when v ? 'credit_days' then v_credit else credit_days end,
      rating = case when v ? 'rating' then v_rating else rating end,
      active = case when v ? 'active' then v_active else active end,
      notes = case when v ? 'notes' then nullif(trim(coalesce(v ->> 'notes', '')), '') else notes end
    where id = v_id and firm_id = p_firm_id;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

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
  if exists (select 1 from public.purchase_bills where vendor_id = v_vendor.id and lower(bill_no) = lower(v_no) and not cancelled) then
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
    and exists (select 1 from public.goods_receipt_lines gl join public.goods_receipts g on g.id = gl.grn_id
                where g.po_id = o.id and gl.received_qty > 0)
  order by mr.delivered_at;
end;
$$;

create or replace function public.save_invoice_draft(p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_old public.sales_invoices;
  v_project public.projects;
  v_kind public.invoice_kind;
  v_orig public.sales_invoices;
  v_pos text;
  v_due date;
  l jsonb;
  v_n int := 0;
  v_qty numeric;
  v_rate bigint;
  v_gst numeric;
  v_var uuid;
  v_ms uuid;
  v_total bigint;
begin
  select * into v_project from public.projects where id = public.try_uuid(v ->> 'project_id');
  if v_project.id is null or not public.has_permission(v_project.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_project.firm_id, false);
  if v_id is not null then
    select * into v_old from public.sales_invoices where id = v_id for update;
    if v_old.id is null or v_old.firm_id <> v_project.firm_id or v_old.project_id <> v_project.id then
      raise exception 'invalid_input';
    end if;
    if v_old.status <> 'draft' then
      raise exception 'invoice_locked';
    end if;
  end if;
  begin
    v_kind := coalesce(v ->> 'kind', 'tax_invoice')::public.invoice_kind;
    v_due := (v ->> 'due_date')::date;
  exception when others then
    raise exception 'invalid_input';
  end;
  v_pos := coalesce(nullif(trim(coalesce(v ->> 'place_of_supply', '')), ''),
                    (select state_code from public.firms where id = v_project.firm_id));
  if v_pos is null or v_pos !~ '^[0-9]{2}$' or jsonb_typeof(v -> 'lines') <> 'array' or jsonb_array_length(v -> 'lines') = 0 then
    raise exception 'invalid_input';
  end if;
  if nullif(upper(trim(coalesce(v ->> 'client_gstin', ''))), '') is not null
     and not public.is_valid_gstin(upper(trim(v ->> 'client_gstin'))) then
    raise exception 'invalid_gstin';
  end if;
  if v_kind = 'credit_note' then
    select * into v_orig from public.sales_invoices where id = public.try_uuid(v ->> 'original_invoice_id');
    if v_orig.id is null or v_orig.project_id <> v_project.id or v_orig.kind <> 'tax_invoice' or v_orig.status <> 'issued' then
      raise exception 'invalid_input';
    end if;
  end if;

  if v_id is null then
    insert into public.sales_invoices (firm_id, kind, project_id, client_name, client_gstin, client_address, place_of_supply,
                                       due_date, notes, original_invoice_id, created_by)
    values (v_project.firm_id, v_kind, v_project.id,
            coalesce(nullif(trim(coalesce(v ->> 'client_name', '')), ''), v_project.client_name, v_project.name),
            nullif(upper(trim(coalesce(v ->> 'client_gstin', ''))), ''),
            coalesce(nullif(trim(coalesce(v ->> 'client_address', '')), ''), v_project.site_address),
            v_pos, v_due, nullif(trim(coalesce(v ->> 'notes', '')), ''), v_orig.id, auth.uid())
    returning id into v_id;
  else
    update public.sales_invoices set kind = v_kind,
      client_name = coalesce(nullif(trim(coalesce(v ->> 'client_name', '')), ''), v_project.client_name, v_project.name),
      client_gstin = nullif(upper(trim(coalesce(v ->> 'client_gstin', ''))), ''),
      client_address = coalesce(nullif(trim(coalesce(v ->> 'client_address', '')), ''), v_project.site_address),
      place_of_supply = v_pos, due_date = v_due, notes = nullif(trim(coalesce(v ->> 'notes', '')), ''),
      original_invoice_id = v_orig.id
    where id = v_id;
    delete from public.sales_invoice_lines where invoice_id = v_id;
  end if;

  for l in select value from jsonb_array_elements(v -> 'lines') loop
    v_n := v_n + 1;
    begin
      v_qty := (l ->> 'qty')::numeric;
      v_rate := (l ->> 'rate_paise')::bigint;
      v_gst := coalesce((l ->> 'gst_rate')::numeric, 18);
      v_var := public.try_uuid(l ->> 'variation_id');
      v_ms := public.try_uuid(l ->> 'milestone_id');
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_qty is null or v_qty <= 0 or v_rate is null or v_rate < 0 or not public.gst_rate_ok(v_gst)
       or char_length(trim(coalesce(l ->> 'description', ''))) not between 1 and 300 then
      raise exception 'invalid_input';
    end if;
    if v_var is not null and (
         not exists (select 1 from public.variations where id = v_var and project_id = v_project.id and status = 'approved')
         or exists (select 1 from public.sales_invoice_lines sl join public.sales_invoices si on si.id = sl.invoice_id
                    where sl.variation_id = v_var and si.id <> v_id and si.status in ('draft', 'issued'))) then
      raise exception 'invalid_input';
    end if;
    if v_ms is not null and (
         not exists (select 1 from public.billing_milestones where id = v_ms and project_id = v_project.id
                     and (invoice_id is null or invoice_id = v_id))
         or (v_kind = 'tax_invoice' and exists (
               select 1 from public.sales_invoice_lines sl join public.sales_invoices si on si.id = sl.invoice_id
               where sl.milestone_id = v_ms and si.id <> v_id and si.kind = 'tax_invoice' and si.status in ('draft', 'issued')))) then
      raise exception 'invalid_input';
    end if;
    insert into public.sales_invoice_lines (firm_id, invoice_id, position, description, hsn_sac, qty, unit, rate_paise, gst_rate,
                                            variation_id, milestone_id)
    values (v_project.firm_id, v_id, v_n, trim(l ->> 'description'), nullif(trim(coalesce(l ->> 'hsn_sac', '')), ''), v_qty,
            nullif(trim(coalesce(l ->> 'unit', '')), ''), v_rate, v_gst, v_var, v_ms);
  end loop;

  perform public.invoice_totals(v_id);
  if v_kind = 'credit_note' then
    select total_paise into v_total from public.sales_invoices where id = v_id;
    if v_total > public.invoice_balance(v_orig.id) then
      raise exception 'over_allocated';
    end if;
  end if;
  return v_id;
exception when check_violation then
  raise exception 'invalid_input';
end;
$$;

create or replace function public.issue_invoice(p_invoice uuid, p_issue_date date)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  i public.sales_invoices;
  f public.firms;
  v_date date := coalesce(p_issue_date, public.ist_date(now()));
  v_no text;
  v_fy text := public.fy_of(coalesce(p_issue_date, public.ist_date(now())));
begin
  select * into i from public.sales_invoices where id = p_invoice for update;
  if i.id is null or not public.has_permission(i.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(i.firm_id, false);
  if i.status <> 'draft' then
    raise exception 'invoice_locked';
  end if;
  if v_date > public.ist_date(now()) + 7 then
    raise exception 'invalid_time';
  end if;
  select * into f from public.firms where id = i.firm_id;
  if i.kind <> 'proforma' and (f.gstin is null or f.state_code is null or f.address is null) then
    raise exception 'firm_profile_incomplete';
  end if;
  if not exists (select 1 from public.sales_invoice_lines where invoice_id = i.id) then
    raise exception 'invalid_input';
  end if;
  if i.kind = 'credit_note' then
    perform 1 from public.sales_invoices where id = i.original_invoice_id for update;
  end if;
  if i.kind = 'tax_invoice' and exists (
       select 1 from public.billing_milestones m
       where m.id in (select milestone_id from public.sales_invoice_lines where invoice_id = i.id and milestone_id is not null)
         and m.invoice_id is not null and m.invoice_id <> i.id) then
    raise exception 'invalid_input';
  end if;
  perform public.invoice_totals(i.id);
  if i.kind = 'credit_note' and (select total_paise from public.sales_invoices where id = i.id) > public.invoice_balance(i.original_invoice_id) then
    raise exception 'over_allocated';
  end if;
  v_no := public.next_doc_no(i.firm_id, case i.kind when 'tax_invoice' then 'INV' when 'proforma' then 'PI' else 'CN' end, v_fy);
  update public.sales_invoices
  set status = 'issued', number = v_no, fy = v_fy, issue_date = v_date, issued_by = auth.uid(), issued_at = now(),
      public_token = encode(extensions.gen_random_bytes(16), 'hex'), firm_snapshot = public.invoice_firm_json(i.firm_id),
      updated_at = now()
  where id = i.id;
  if i.kind = 'tax_invoice' then
    update public.billing_milestones m set invoice_id = i.id
    where m.id in (select milestone_id from public.sales_invoice_lines where invoice_id = i.id and milestone_id is not null);
  elsif i.kind = 'credit_note' and (select o.total_paise - coalesce((select sum(c.total_paise) from public.sales_invoices c
                                     where c.original_invoice_id = o.id and c.status = 'issued'), 0)
                                    from public.sales_invoices o where o.id = i.original_invoice_id) <= 0 then
    update public.billing_milestones set invoice_id = null where invoice_id = i.original_invoice_id;
  end if;
  return v_no;
end;
$$;

create or replace function public.invoice_body_json(p_invoice uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('kind', i.kind, 'status', i.status, 'number', i.number, 'fy', i.fy, 'issue_date', i.issue_date,
    'due_date', i.due_date, 'client_name', i.client_name, 'client_gstin', i.client_gstin, 'client_address', i.client_address,
    'place_of_supply', i.place_of_supply, 'intra_state', i.intra_state, 'taxable_paise', i.taxable_paise,
    'cgst_paise', i.cgst_paise, 'sgst_paise', i.sgst_paise, 'igst_paise', i.igst_paise, 'round_off_paise', i.round_off_paise,
    'total_paise', i.total_paise, 'notes', i.notes, 'balance_paise', public.invoice_balance(i.id),
    'original_number', (select number from public.sales_invoices o where o.id = i.original_invoice_id),
    'firm', coalesce(i.firm_snapshot, public.invoice_firm_json(i.firm_id)),
    'lines', coalesce((select jsonb_agg(jsonb_build_object('description', l.description, 'hsn_sac', l.hsn_sac, 'qty', l.qty,
                         'unit', l.unit, 'rate_paise', l.rate_paise, 'gst_rate', l.gst_rate, 'taxable_paise', l.taxable_paise,
                         'tax_paise', l.tax_paise) order by l.position)
                       from public.sales_invoice_lines l where l.invoice_id = i.id), '[]'::jsonb))
  from public.sales_invoices i where i.id = p_invoice
$$;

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
    'unallocated_paise', p.amount_paise - coalesce((select sum(a.amount_paise) from public.vendor_payment_allocations a
                                                    where a.payment_id = p.id), 0),
    'allocations', coalesce((select jsonb_agg(jsonb_build_object('bill_id', a.bill_id, 'bill_no', b.bill_no, 'amount_paise', a.amount_paise))
                             from public.vendor_payment_allocations a join public.purchase_bills b on b.id = a.bill_id
                             where a.payment_id = p.id), '[]'::jsonb))
  from public.payments p join public.vendors v on v.id = p.vendor_id
  where p.firm_id = p_firm and p.party = 'vendor'
    and case p_filter when 'to_pay' then p.status = 'pending' when 'to_confirm' then p.status = 'pending_verification' else true end
  order by p.created_at desc;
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
        'unallocated_paise', r.amount_paise - coalesce((select sum(a.amount_paise) from public.receipt_allocations a
                                                        where a.receipt_id = r.id), 0),
        'allocations', coalesce((select jsonb_agg(jsonb_build_object('invoice_id', a.invoice_id, 'invoice_number', i.number,
                                                                     'amount_paise', a.amount_paise))
                                 from public.receipt_allocations a join public.sales_invoices i on i.id = a.invoice_id
                                 where a.receipt_id = r.id), '[]'::jsonb)) order by r.received_on desc, r.number desc)
      from public.client_receipts r where r.project_id = p_project), '[]'::jsonb));
end;
$$;


-- Applies the unallocated part of a vendor payment (an advance) to the vendor's bills.
-- p_allocations = {bill_id: amount_paise}; each ≤ the bill's outstanding, the sum ≤ what is left of the payment.
create or replace function public.allocate_vendor_advance(p_payment uuid, p_allocations jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  p public.payments;
  v_map jsonb := coalesce(p_allocations, '{}');
  r record;
  v_bill public.purchase_bills;
  v_amt bigint;
  v_sum bigint := 0;
begin
  select * into p from public.payments where id = p_payment for update;
  if p.id is null or p.party <> 'vendor' or not public.has_permission(p.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p.firm_id, false);
  if p.status = 'rejected' then
    raise exception 'invalid_state';
  end if;
  if jsonb_typeof(v_map) <> 'object' or v_map = '{}'::jsonb then
    raise exception 'invalid_input';
  end if;
  for r in select key, value from jsonb_each_text(v_map) order by key loop
    select * into v_bill from public.purchase_bills where id = public.try_uuid(r.key) for update;
    begin
      v_amt := r.value::bigint;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_bill.id is null or v_bill.vendor_id <> p.vendor_id or v_bill.cancelled or v_amt is null or v_amt <= 0 then
      raise exception 'invalid_input';
    end if;
    if v_amt > public.bill_outstanding(v_bill.id) then
      raise exception 'over_allocated';
    end if;
    v_sum := v_sum + v_amt;
  end loop;
  if v_sum > p.amount_paise - coalesce((select sum(amount_paise) from public.vendor_payment_allocations where payment_id = p.id), 0) then
    raise exception 'over_allocated';
  end if;
  insert into public.vendor_payment_allocations (payment_id, bill_id, firm_id, amount_paise)
  select p.id, public.try_uuid(key), p.firm_id, value::bigint from jsonb_each_text(v_map)
  on conflict (payment_id, bill_id) do update set amount_paise = public.vendor_payment_allocations.amount_paise + excluded.amount_paise;
  update public.payments set kind = 'vendor_bill' where id = p.id and kind = 'vendor_advance';
end;
$$;

-- Applies the unallocated part of a client receipt to the project's issued tax invoices.
create or replace function public.allocate_receipt(p_receipt uuid, p_allocations jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  rc public.client_receipts;
  v_map jsonb := coalesce(p_allocations, '{}');
  r record;
  v_inv public.sales_invoices;
  v_amt bigint;
  v_sum bigint := 0;
begin
  select * into rc from public.client_receipts where id = p_receipt for update;
  if rc.id is null or not public.has_permission(rc.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(rc.firm_id, false);
  if rc.cancelled then
    raise exception 'invalid_state';
  end if;
  if jsonb_typeof(v_map) <> 'object' or v_map = '{}'::jsonb then
    raise exception 'invalid_input';
  end if;
  for r in select key, value from jsonb_each_text(v_map) order by key loop
    select * into v_inv from public.sales_invoices where id = public.try_uuid(r.key) for update;
    begin
      v_amt := r.value::bigint;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_inv.id is null or v_inv.project_id <> rc.project_id or v_inv.kind <> 'tax_invoice' or v_inv.status <> 'issued'
       or v_amt is null or v_amt <= 0 then
      raise exception 'invalid_input';
    end if;
    if v_amt > public.invoice_balance(v_inv.id) then
      raise exception 'over_allocated';
    end if;
    v_sum := v_sum + v_amt;
  end loop;
  if v_sum > rc.amount_paise - coalesce((select sum(amount_paise) from public.receipt_allocations where receipt_id = rc.id), 0) then
    raise exception 'over_allocated';
  end if;
  insert into public.receipt_allocations (receipt_id, invoice_id, firm_id, amount_paise)
  select rc.id, public.try_uuid(key), rc.firm_id, value::bigint from jsonb_each_text(v_map)
  on conflict (receipt_id, invoice_id) do update set amount_paise = public.receipt_allocations.amount_paise + excluded.amount_paise;
end;
$$;

grant execute on function public.allocate_vendor_advance(uuid, jsonb) to authenticated;
grant execute on function public.allocate_receipt(uuid, jsonb) to authenticated;
