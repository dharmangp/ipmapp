-- Stage 7B review fixes.
-- C1  get_invoice returns each line's BOQ link, and a running-bill draft can't be re-saved without its BOQ links.
-- I3  the wages journal credits the worker with earned less deductions (advance recovery settles the worker's own
--     advance, which was paid to the worker's ledger).
-- I4  credit notes go out as "Credit Note" vouchers.
-- I6  a default ledger name shared by two sources gets a "(kind xxxx)" suffix so parties never merge in Tally.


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
    'line_refs', coalesce((select jsonb_agg(jsonb_build_object('variation_id', l.variation_id, 'milestone_id', l.milestone_id, 'boq_line_id', l.boq_line_id)
                                            order by l.position)
                           from public.sales_invoice_lines l where l.invoice_id = i.id), '[]'::jsonb));
end;
$$;

create or replace function public.invoice_draft_write(p jsonb)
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
  v_boq uuid;
  v_old_boq uuid[] := '{}';
  v_total bigint;
begin
  select * into v_project from public.projects where id = public.try_uuid(v ->> 'project_id');
  if v_project.id is null then
    raise exception 'not_authorized';
  end if;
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
    v_old_boq := array(select distinct boq_line_id from public.sales_invoice_lines where invoice_id = v_id and boq_line_id is not null);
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
      v_boq := public.try_uuid(l ->> 'boq_line_id');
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
    if v_boq is not null and (v_kind <> 'tax_invoice'
         or not exists (select 1 from public.boq_lines where id = v_boq and project_id = v_project.id)) then
      raise exception 'invalid_input';
    end if;
    insert into public.sales_invoice_lines (firm_id, invoice_id, position, description, hsn_sac, qty, unit, rate_paise, gst_rate,
                                            variation_id, milestone_id, boq_line_id)
    values (v_project.firm_id, v_id, v_n, trim(l ->> 'description'), nullif(trim(coalesce(l ->> 'hsn_sac', '')), ''), v_qty,
            nullif(trim(coalesce(l ->> 'unit', '')), ''), v_rate, v_gst, v_var, v_ms, v_boq);
  end loop;

  -- A running-bill draft keeps every BOQ link it had (an editor that drops them would un-bill the work).
  if exists (select 1 from unnest(v_old_boq) b where b not in (select boq_line_id from public.sales_invoice_lines
                                                            where invoice_id = v_id and boq_line_id is not null)) then
    raise exception 'invalid_input';
  end if;

  -- No BOQ line may be billed beyond its measured quantity, across every non-cancelled invoice.
  perform 1 from public.boq_lines where id in (select boq_line_id from public.sales_invoice_lines where invoice_id = v_id) for update;
  if exists (select 1 from (select distinct boq_line_id from public.sales_invoice_lines where invoice_id = v_id and boq_line_id is not null) x
             cross join lateral public.boq_line_qtys(x.boq_line_id) q where q.billed_qty > q.measured_qty) then
    raise exception 'over_billed';
  end if;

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

-- The default ledger name, with a suffix when another source of the firm has the same name. Internal.
create or replace function public.tally_default_name(p_firm uuid, p_kind text, p_id uuid, p_name text)
returns text language sql stable security definer set search_path = ''
as $$
  select case when exists (
    select 1 from (
      select 'vendor' k, id, name from public.vendors where firm_id = p_firm
      union all select 'worker', id, name from public.workers where firm_id = p_firm
      union all select 'contractor', id, name from public.contractors where firm_id = p_firm
      union all select 'cost_head', id, name from public.cost_heads where firm_id = p_firm
      union all select 'client', p.id, public.tally_client_name(p) from public.projects p where p.firm_id = p_firm) s
    where lower(s.name) = lower(p_name) and not (s.k = p_kind and s.id = p_id))
  then p_name || ' (' || replace(p_kind, '_', ' ') || ' ' || right(p_id::text, 6) || ')' else p_name end
$$;

create or replace function public.tally_e(p_firm uuid, p_kind text, p_source uuid, p_default text, p_amount bigint, p_material boolean default false)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'ledger', coalesce(m.ledger_name, case when p_source is null then p_default else public.tally_default_name(p_firm, p_kind, p_source, p_default) end), 'group', public.tally_group(p_kind, p_material), 'kind', p_kind, 'source_id', p_source,
    'default_name', case when p_source is null then p_default else public.tally_default_name(p_firm, p_kind, p_source, p_default) end, 'mapped', m.ledger_name is not null, 'amount_paise', p_amount)
  from (select 1) one
  left join public.tally_ledger_map m on m.firm_id = p_firm and m.kind = p_kind and m.source_id is not distinct from p_source
$$;

create or replace function public.tally_vouchers(p_firm uuid, p_type public.tally_voucher_type, p_from date, p_to date, p_include_exported boolean)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  f public.firms;
  v jsonb;
begin
  if not public.has_permission(p_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'invalid_dates';
  end if;
  select * into f from public.firms where id = p_firm;

  if p_type = 'purchase' then
    select coalesce(jsonb_agg(x order by x ->> 'date', x ->> 'number'), '[]'::jsonb) into v from (
      select jsonb_build_object('source_table', 'purchase_bills', 'source_id', b.id, 'date', b.bill_date, 'number', b.bill_no,
        'narration', 'Bill ' || b.bill_no || ' · ' || vd.name,
        'entries', public.tally_nonzero(jsonb_build_array(
          public.tally_e(p_firm, 'cost_head', ch.id, ch.name, b.taxable_paise, ch.system_key = 'material'),
          public.tally_e(p_firm, 'input_cgst', null, 'Input CGST', case when s.intra then b.gst_paise / 2 else 0 end),
          public.tally_e(p_firm, 'input_sgst', null, 'Input SGST', case when s.intra then b.gst_paise - b.gst_paise / 2 else 0 end),
          public.tally_e(p_firm, 'input_igst', null, 'Input IGST', case when s.intra then 0 else b.gst_paise end),
          public.tally_e(p_firm, 'round_off', null, 'Round off', b.total_paise - b.taxable_paise - b.gst_paise),
          public.tally_e(p_firm, 'vendor', vd.id, vd.name, -b.total_paise)))) x
      from public.purchase_bills b
      join public.vendors vd on vd.id = b.vendor_id
      join public.cost_heads ch on ch.id = b.cost_head_id
      cross join lateral (select coalesce(b.vendor_gstin is null or left(b.vendor_gstin, 2) = f.state_code, true) as intra) s
      where b.firm_id = p_firm and not b.cancelled and b.bill_date between p_from and p_to
        and (p_include_exported or not exists (select 1 from public.tally_export_items t where t.firm_id = p_firm and t.voucher_type = p_type
                                                 and t.source_table = 'purchase_bills' and t.source_id = b.id))) q;

  elsif p_type = 'sales' then
    select coalesce(jsonb_agg(x order by x ->> 'date', x ->> 'number'), '[]'::jsonb) into v from (
      select jsonb_build_object('source_table', 'sales_invoices', 'source_id', i.id, 'date', i.issue_date, 'number', i.number,
        'vch_type', case when i.kind = 'credit_note' then 'Credit Note' else 'Sales' end,
        'narration', case when i.kind = 'credit_note' then 'Credit note ' else 'Invoice ' end || i.number || ' · ' || p.name,
        'entries', public.tally_nonzero(jsonb_build_array(
          public.tally_e(p_firm, 'client', p.id, public.tally_client_name(p), sg.s * i.total_paise),
          public.tally_e(p_firm, 'sales', null, 'Sales', -sg.s * i.taxable_paise),
          public.tally_e(p_firm, 'output_cgst', null, 'Output CGST', -sg.s * i.cgst_paise),
          public.tally_e(p_firm, 'output_sgst', null, 'Output SGST', -sg.s * i.sgst_paise),
          public.tally_e(p_firm, 'output_igst', null, 'Output IGST', -sg.s * i.igst_paise),
          public.tally_e(p_firm, 'round_off', null, 'Round off',
                         -sg.s * (i.total_paise - i.taxable_paise - i.cgst_paise - i.sgst_paise - i.igst_paise))))) x
      from public.sales_invoices i
      join public.projects p on p.id = i.project_id
      cross join lateral (select case when i.kind = 'credit_note' then -1 else 1 end as s) sg
      where i.firm_id = p_firm and i.status = 'issued' and i.kind in ('tax_invoice', 'credit_note') and i.issue_date between p_from and p_to
        and (p_include_exported or not exists (select 1 from public.tally_export_items t where t.firm_id = p_firm and t.voucher_type = p_type
                                                 and t.source_table = 'sales_invoices' and t.source_id = i.id))) q;

  elsif p_type = 'payment' then
    select coalesce(jsonb_agg(x order by x ->> 'date', x ->> 'number'), '[]'::jsonb) into v from (
      select jsonb_build_object('source_table', 'payments', 'source_id', pm.id, 'date', pm.paid_on,
        'number', coalesce(nullif(pm.reference, ''), 'PAY-' || left(pm.id::text, 8)),
        'narration', coalesce(pm.note, pm.kind::text),
        'entries', public.tally_nonzero(jsonb_build_array(
          case pm.party
            when 'vendor' then public.tally_e(p_firm, 'vendor', pm.vendor_id, (select name from public.vendors where id = pm.vendor_id), pm.amount_paise)
            when 'worker' then public.tally_e(p_firm, 'worker', pm.worker_id, (select name from public.workers where id = pm.worker_id), pm.amount_paise)
            when 'contractor' then public.tally_e(p_firm, 'contractor', pm.contractor_id,
                                                  (select name from public.contractors where id = pm.contractor_id), pm.amount_paise)
            else public.tally_e(p_firm, 'chowk', null, 'Chowk labour', pm.amount_paise) end,
          case when pm.mode = 'cash' then public.tally_e(p_firm, 'cash', null, 'Cash', -pm.amount_paise)
               else public.tally_e(p_firm, 'bank', null, 'Bank', -pm.amount_paise) end))) x
      from public.payments pm
      where pm.firm_id = p_firm and pm.status = 'confirmed' and pm.paid_on between p_from and p_to
        and (p_include_exported or not exists (select 1 from public.tally_export_items t where t.firm_id = p_firm and t.voucher_type = p_type
                                                 and t.source_table = 'payments' and t.source_id = pm.id))
      union all
      select jsonb_build_object('source_table', 'expenses', 'source_id', e.id, 'date', e.spent_on, 'number', 'EXP-' || left(e.id::text, 8),
        'narration', e.description,
        'entries', public.tally_nonzero(jsonb_build_array(
          public.tally_e(p_firm, 'cost_head', ch.id, ch.name, e.amount_paise, ch.system_key = 'material'),
          case when e.petty_cash then public.tally_e(p_firm, 'cash', null, 'Cash', -e.amount_paise)
               else public.tally_e(p_firm, 'bank', null, 'Bank', -e.amount_paise) end)))
      from public.expenses e join public.cost_heads ch on ch.id = e.cost_head_id
      where e.firm_id = p_firm and e.status = 'approved' and e.spent_on between p_from and p_to
        and (p_include_exported or not exists (select 1 from public.tally_export_items t where t.firm_id = p_firm and t.voucher_type = p_type
                                                 and t.source_table = 'expenses' and t.source_id = e.id))) q;

  elsif p_type = 'receipt' then
    select coalesce(jsonb_agg(x order by x ->> 'date', x ->> 'number'), '[]'::jsonb) into v from (
      select jsonb_build_object('source_table', 'client_receipts', 'source_id', r.id, 'date', r.received_on, 'number', r.number,
        'narration', 'Receipt ' || r.number || coalesce(' · ' || r.reference, ''),
        'entries', public.tally_nonzero(jsonb_build_array(
          case when r.mode = 'cash' then public.tally_e(p_firm, 'cash', null, 'Cash', r.amount_paise)
               else public.tally_e(p_firm, 'bank', null, 'Bank', r.amount_paise) end,
          public.tally_e(p_firm, 'client', p.id, public.tally_client_name(p), -r.amount_paise)))) x
      from public.client_receipts r join public.projects p on p.id = r.project_id
      where r.firm_id = p_firm and not r.cancelled and r.received_on between p_from and p_to
        and (p_include_exported or not exists (select 1 from public.tally_export_items t where t.firm_id = p_firm and t.voucher_type = p_type
                                                 and t.source_table = 'client_receipts' and t.source_id = r.id))) q;

  else -- journal: wages from approved or paid salary sheets, dated the month's last day
    select coalesce(jsonb_agg(x order by x ->> 'date', x ->> 'number'), '[]'::jsonb) into v from (
      select jsonb_build_object('source_table', 'salary_sheet_lines', 'source_id', sl.id, 'date', d.day,
        'number', 'SAL-' || to_char(sh.month, 'YYYY-MM') || '-' || left(sl.id::text, 4),
        'narration', 'Wages ' || to_char(sh.month, 'Mon YYYY') || ' · ' || w.name,
        'entries', public.tally_nonzero(jsonb_build_array(
          public.tally_e(p_firm, 'wages', null, 'Wages', a.earned),
          public.tally_e(p_firm, 'worker', w.id, w.name, -(a.earned - sl.deductions_paise)),
          public.tally_e(p_firm, 'salary_deductions', null, 'Salary deductions', -sl.deductions_paise)))) x
      from public.salary_sheet_lines sl
      join public.salary_sheets sh on sh.id = sl.sheet_id
      join public.workers w on w.id = sl.worker_id
      cross join lateral (select (sh.month + interval '1 month' - interval '1 day')::date as day) d
      cross join lateral (select sl.gross_paise + sl.ot_paise + sl.allowances_paise as earned) a
      where sl.firm_id = p_firm and sh.status in ('approved', 'paid') and d.day between p_from and p_to
        and (p_include_exported or not exists (select 1 from public.tally_export_items t where t.firm_id = p_firm and t.voucher_type = p_type
                                                 and t.source_table = 'salary_sheet_lines' and t.source_id = sl.id))) q;
  end if;

  return jsonb_build_object(
    'company', coalesce(f.legal_name, f.name),
    'vouchers', v,
    'ledgers', coalesce((select jsonb_agg(distinct jsonb_build_object('name', e ->> 'ledger', 'group', e ->> 'group'))
                         from jsonb_array_elements(v) x, jsonb_array_elements(x -> 'entries') e), '[]'::jsonb),
    'unmapped', coalesce((select jsonb_agg(distinct jsonb_build_object('kind', e ->> 'kind', 'source_id', e ->> 'source_id', 'name', e ->> 'ledger'))
                          from jsonb_array_elements(v) x, jsonb_array_elements(x -> 'entries') e
                          where not (e ->> 'mapped')::boolean and e ->> 'kind' in ('vendor', 'worker', 'contractor', 'client', 'cost_head')),
                         '[]'::jsonb));
end;
$$;

create or replace function public.list_tally_ledgers(p_firm uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_permission(p_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  return query
  select jsonb_build_object('kind', s.kind, 'source_id', s.source_id,
    'default_name', case when s.source_id is null then s.name else public.tally_default_name(p_firm, s.kind, s.source_id, s.name) end, 'group', public.tally_group(s.kind, s.material),
    'ledger_name', (select m.ledger_name from public.tally_ledger_map m where m.firm_id = p_firm and m.kind = s.kind
                    and m.source_id is not distinct from s.source_id))
  from (
    select 'vendor' as kind, id as source_id, name, false as material, 1 as o from public.vendors where firm_id = p_firm
    union all select 'worker', id, name, false, 2 from public.workers where firm_id = p_firm
    union all select 'contractor', id, name, false, 3 from public.contractors where firm_id = p_firm
    union all select 'client', p.id, public.tally_client_name(p), false, 4 from public.projects p where p.firm_id = p_firm
    union all select 'cost_head', id, name, system_key = 'material', 5 from public.cost_heads where firm_id = p_firm
    union all select k, null::uuid, n, false, 6 from (values ('bank', 'Bank'), ('cash', 'Cash'), ('sales', 'Sales'),
      ('output_cgst', 'Output CGST'), ('output_sgst', 'Output SGST'), ('output_igst', 'Output IGST'), ('input_cgst', 'Input CGST'),
      ('input_sgst', 'Input SGST'), ('input_igst', 'Input IGST'), ('round_off', 'Round off'), ('wages', 'Wages'),
      ('staff_advances', 'Staff advances'), ('salary_deductions', 'Salary deductions'), ('chowk', 'Chowk labour')) f(k, n)
  ) s
  order by s.o, s.name;
end;
$$;
