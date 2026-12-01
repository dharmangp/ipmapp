-- Stage 5: GST sales invoices (tax invoice, proforma, credit note). Amounts are recomputed in SQL on every
-- save and at issue; numbers are given only at issue, per kind per financial year, so drafts leave no gaps.

-- Next document number, e.g. INV/2026-27/0001. Locks the counter row. Internal.
create or replace function public.next_doc_no(p_firm uuid, p_prefix text, p_fy text)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  v_n int;
begin
  insert into public.doc_counters (firm_id, prefix, fy, last_no) values (p_firm, p_prefix, p_fy, 1)
  on conflict (firm_id, prefix, fy) do update set last_no = public.doc_counters.last_no + 1
  returning last_no into v_n;
  return p_prefix || '/' || p_fy || '/' || lpad(v_n::text, 4, '0');
end;
$$;

-- Recomputes line and header amounts. Intra-state: CGST = SGST = round(taxable × rate / 200) per line;
-- inter-state: IGST = round(taxable × rate / 100). Round-off to the rupee. Internal.
create or replace function public.invoice_totals(p_invoice uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  i public.sales_invoices;
  v_state text;
  v_intra boolean;
  v_taxable bigint;
  v_half bigint;
  v_igst bigint;
  v_pre bigint;
begin
  select * into i from public.sales_invoices where id = p_invoice;
  select state_code into v_state from public.firms where id = i.firm_id;
  v_intra := coalesce(i.place_of_supply = v_state, true);
  update public.sales_invoice_lines
  set taxable_paise = round(qty * rate_paise),
      tax_paise = case when v_intra then 2 * round(round(qty * rate_paise) * gst_rate / 200)
                       else round(round(qty * rate_paise) * gst_rate / 100) end
  where invoice_id = p_invoice;
  select coalesce(sum(taxable_paise), 0), coalesce(sum(round(taxable_paise * gst_rate / 200)), 0),
         coalesce(sum(round(taxable_paise * gst_rate / 100)), 0)
  into v_taxable, v_half, v_igst
  from public.sales_invoice_lines where invoice_id = p_invoice;
  v_pre := v_taxable + case when v_intra then 2 * v_half else v_igst end;
  update public.sales_invoices
  set intra_state = v_intra, taxable_paise = v_taxable,
      cgst_paise = case when v_intra then v_half else 0 end, sgst_paise = case when v_intra then v_half else 0 end,
      igst_paise = case when v_intra then 0 else v_igst end,
      round_off_paise = round(v_pre / 100.0) * 100 - v_pre,
      total_paise = round(v_pre / 100.0) * 100,
      updated_at = now()
  where id = p_invoice;
end;
$$;

-- Issued tax invoice: total − issued credit notes against it (receipts are added by the client migration).
create or replace function public.invoice_balance(p_invoice uuid)
returns bigint language sql stable security definer set search_path = ''
as $$
  select case when i.status = 'issued' and i.kind = 'tax_invoice'
    then i.total_paise - coalesce((select sum(c.total_paise) from public.sales_invoices c
                                   where c.original_invoice_id = i.id and c.status = 'issued'), 0)
    else 0 end::bigint
  from public.sales_invoices i where i.id = p_invoice
$$;

-- p keys: id?, project_id, kind, client_name?, client_gstin?, client_address?, place_of_supply?, due_date?, notes,
-- original_invoice_id? (credit notes), lines [{description, hsn_sac, qty, unit, rate_paise, gst_rate, variation_id?, milestone_id?}].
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
    if v_ms is not null and not exists (select 1 from public.billing_milestones where id = v_ms and project_id = v_project.id
                                        and (invoice_id is null or invoice_id = v_id)) then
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

create or replace function public.delete_invoice_draft(p_invoice uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  i public.sales_invoices;
begin
  select * into i from public.sales_invoices where id = p_invoice for update;
  if i.id is null or not public.has_permission(i.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(i.firm_id, false);
  if i.status <> 'draft' then
    raise exception 'invoice_locked';
  end if;
  delete from public.sales_invoices where id = i.id;
end;
$$;

-- Issues a draft: checks the firm profile (tax invoices and credit notes), recomputes, numbers it and makes
-- its public link. Returns the number.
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
  perform public.invoice_totals(i.id);
  if i.kind = 'credit_note' and (select total_paise from public.sales_invoices where id = i.id) > public.invoice_balance(i.original_invoice_id) then
    raise exception 'over_allocated';
  end if;
  v_no := public.next_doc_no(i.firm_id, case i.kind when 'tax_invoice' then 'INV' when 'proforma' then 'PI' else 'CN' end, v_fy);
  update public.sales_invoices
  set status = 'issued', number = v_no, fy = v_fy, issue_date = v_date, issued_by = auth.uid(), issued_at = now(),
      public_token = encode(extensions.gen_random_bytes(16), 'hex'), updated_at = now()
  where id = i.id;
  update public.billing_milestones m set invoice_id = i.id
  where m.id in (select milestone_id from public.sales_invoice_lines where invoice_id = i.id and milestone_id is not null);
  return v_no;
end;
$$;

create or replace function public.cancel_invoice(p_invoice uuid, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  i public.sales_invoices;
begin
  select * into i from public.sales_invoices where id = p_invoice for update;
  if i.id is null or not public.has_permission(i.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(i.firm_id, false);
  if i.status <> 'issued'
     or exists (select 1 from public.receipt_allocations a join public.client_receipts r on r.id = a.receipt_id
                where a.invoice_id = i.id and not r.cancelled)
     or exists (select 1 from public.sales_invoices c where c.original_invoice_id = i.id and c.status = 'issued') then
    raise exception 'invalid_state';
  end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'invalid_input';
  end if;
  update public.sales_invoices set status = 'cancelled', cancel_reason = trim(p_reason), public_token = null, updated_at = now()
  where id = i.id;
  update public.billing_milestones set invoice_id = null where invoice_id = i.id;
end;
$$;

create or replace function public.reset_invoice_link(p_invoice uuid)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  i public.sales_invoices;
  v_token text := encode(extensions.gen_random_bytes(16), 'hex');
begin
  select * into i from public.sales_invoices where id = p_invoice for update;
  if i.id is null or not public.has_permission(i.firm_id, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  if i.status <> 'issued' then
    raise exception 'invalid_state';
  end if;
  update public.sales_invoices set public_token = v_token where id = i.id;
  return v_token;
end;
$$;

-- The firm details printed on an invoice (bank details included: the client pays into them). Internal.
create or replace function public.invoice_firm_json(p_firm uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('name', coalesce(f.legal_name, f.name), 'address', f.address, 'phone', f.phone, 'email', f.email,
    'gstin', f.gstin, 'state_code', f.state_code, 'logo_path', f.logo_path, 'invoice_terms', f.invoice_terms,
    'bank_name', f.bank_name, 'bank_account', f.bank_account, 'bank_ifsc', f.bank_ifsc, 'upi_id', f.upi_id)
  from public.firms f where f.id = p_firm
$$;

-- Invoice body shared by get_invoice and public_invoice (no ids). Internal.
create or replace function public.invoice_body_json(p_invoice uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('kind', i.kind, 'status', i.status, 'number', i.number, 'fy', i.fy, 'issue_date', i.issue_date,
    'due_date', i.due_date, 'client_name', i.client_name, 'client_gstin', i.client_gstin, 'client_address', i.client_address,
    'place_of_supply', i.place_of_supply, 'intra_state', i.intra_state, 'taxable_paise', i.taxable_paise,
    'cgst_paise', i.cgst_paise, 'sgst_paise', i.sgst_paise, 'igst_paise', i.igst_paise, 'round_off_paise', i.round_off_paise,
    'total_paise', i.total_paise, 'notes', i.notes, 'balance_paise', public.invoice_balance(i.id),
    'original_number', (select number from public.sales_invoices o where o.id = i.original_invoice_id),
    'firm', public.invoice_firm_json(i.firm_id),
    'lines', coalesce((select jsonb_agg(jsonb_build_object('description', l.description, 'hsn_sac', l.hsn_sac, 'qty', l.qty,
                         'unit', l.unit, 'rate_paise', l.rate_paise, 'gst_rate', l.gst_rate, 'taxable_paise', l.taxable_paise,
                         'tax_paise', l.tax_paise) order by l.position)
                       from public.sales_invoice_lines l where l.invoice_id = i.id), '[]'::jsonb))
  from public.sales_invoices i where i.id = p_invoice
$$;

create or replace function public.get_invoice(p_invoice uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  i public.sales_invoices;
begin
  select * into i from public.sales_invoices where id = p_invoice;
  if i.id is null or not public.can_view_accounts(i.firm_id) then
    raise exception 'not_authorized';
  end if;
  return public.invoice_body_json(i.id) || jsonb_build_object(
    'id', i.id, 'project_id', i.project_id, 'project_name', (select name from public.projects where id = i.project_id),
    'original_invoice_id', i.original_invoice_id, 'public_token', i.public_token, 'cancel_reason', i.cancel_reason,
    'created_at', i.created_at,
    'line_refs', coalesce((select jsonb_agg(jsonb_build_object('variation_id', l.variation_id, 'milestone_id', l.milestone_id)
                                            order by l.position)
                           from public.sales_invoice_lines l where l.invoice_id = i.id), '[]'::jsonb));
end;
$$;

-- p_project null lists every project. Filters: draft, issued, unpaid (issued tax invoices with a balance), all.
create or replace function public.list_invoices(p_firm uuid, p_project uuid, p_filter text)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_accounts(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select jsonb_build_object('id', i.id, 'kind', i.kind, 'status', i.status, 'number', i.number, 'issue_date', i.issue_date,
    'due_date', i.due_date, 'project_id', i.project_id, 'project_name', p.name, 'client_name', i.client_name,
    'total_paise', i.total_paise, 'balance_paise', public.invoice_balance(i.id), 'created_at', i.created_at)
  from public.sales_invoices i join public.projects p on p.id = i.project_id
  where i.firm_id = p_firm and (p_project is null or i.project_id = p_project)
    and case coalesce(p_filter, 'all')
          when 'draft' then i.status = 'draft'
          when 'issued' then i.status = 'issued'
          when 'unpaid' then i.status = 'issued' and i.kind = 'tax_invoice' and public.invoice_balance(i.id) > 0
          else true end
  order by coalesce(i.issue_date, i.created_at::date) desc, i.created_at desc;
end;
$$;

-- The public, read-only view behind a shared link. Null unless the token belongs to an issued invoice.
create or replace function public.public_invoice(p_token text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_id uuid;
begin
  if p_token is null or char_length(p_token) < 16 then
    return null;
  end if;
  select id into v_id from public.sales_invoices where public_token = p_token and status = 'issued';
  if v_id is null then
    return null;
  end if;
  return public.invoice_body_json(v_id);
end;
$$;

grant execute on function public.invoice_balance(uuid) to authenticated;
grant execute on function public.save_invoice_draft(jsonb) to authenticated;
grant execute on function public.delete_invoice_draft(uuid) to authenticated;
grant execute on function public.issue_invoice(uuid, date) to authenticated;
grant execute on function public.cancel_invoice(uuid, text) to authenticated;
grant execute on function public.reset_invoice_link(uuid) to authenticated;
grant execute on function public.get_invoice(uuid) to authenticated;
grant execute on function public.list_invoices(uuid, uuid, text) to authenticated;
grant execute on function public.public_invoice(text) to anon, authenticated;
