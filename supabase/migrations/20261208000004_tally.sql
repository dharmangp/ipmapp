-- Stage 7B: Tally export. The server builds balanced vouchers (debit > 0, credit < 0) with ledger names from the
-- firm's mapping or sensible defaults; the app renders TallyPrime XML and the Excel day book. An export log keeps
-- each source row from going out twice.

create or replace function public.tally_group(p_kind text, p_material boolean default false)
returns text language sql immutable set search_path = ''
as $$
  select case p_kind
    when 'vendor' then 'Sundry Creditors' when 'worker' then 'Sundry Creditors' when 'contractor' then 'Sundry Creditors'
    when 'client' then 'Sundry Debtors'
    when 'cost_head' then case when p_material then 'Purchase Accounts' else 'Indirect Expenses' end
    when 'bank' then 'Bank Accounts' when 'cash' then 'Cash-in-Hand' when 'sales' then 'Sales Accounts'
    when 'output_cgst' then 'Duties & Taxes' when 'output_sgst' then 'Duties & Taxes' when 'output_igst' then 'Duties & Taxes'
    when 'input_cgst' then 'Duties & Taxes' when 'input_sgst' then 'Duties & Taxes' when 'input_igst' then 'Duties & Taxes'
    when 'staff_advances' then 'Loans & Advances (Asset)' when 'salary_deductions' then 'Indirect Incomes'
    else 'Indirect Expenses' end
$$;

-- One voucher entry: the mapped ledger name (or the default), its group, and the signed amount. Internal.
create or replace function public.tally_e(p_firm uuid, p_kind text, p_source uuid, p_default text, p_amount bigint, p_material boolean default false)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'ledger', coalesce(m.ledger_name, p_default), 'group', public.tally_group(p_kind, p_material), 'kind', p_kind, 'source_id', p_source,
    'default_name', p_default, 'mapped', m.ledger_name is not null, 'amount_paise', p_amount)
  from (select 1) one
  left join public.tally_ledger_map m on m.firm_id = p_firm and m.kind = p_kind and m.source_id is not distinct from p_source
$$;

-- Drops zero entries from a built entry array. Internal.
create or replace function public.tally_nonzero(p_entries jsonb)
returns jsonb language sql immutable set search_path = ''
as $$ select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(p_entries) e where (e ->> 'amount_paise')::bigint <> 0 $$;

create or replace function public.tally_client_name(p public.projects)
returns text language sql immutable set search_path = ''
as $$ select case when p.client_name is not null then p.client_name || ' (' || p.name || ')' else p.name end $$;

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
          public.tally_e(p_firm, 'worker', w.id, w.name, -(a.earned - sl.deductions_paise - sl.advance_recovered_paise)),
          public.tally_e(p_firm, 'staff_advances', null, 'Staff advances', -sl.advance_recovered_paise),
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

-- Every ledger source of the firm with its default and mapped name.
create or replace function public.list_tally_ledgers(p_firm uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_permission(p_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  return query
  select jsonb_build_object('kind', s.kind, 'source_id', s.source_id, 'default_name', s.name, 'group', public.tally_group(s.kind, s.material),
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

create or replace function public.set_tally_ledger(p_firm uuid, p_kind text, p_source uuid, p_name text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_name text := nullif(trim(coalesce(p_name, '')), '');
  v_ok boolean;
begin
  if not public.has_permission(p_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  v_ok := case p_kind
    when 'vendor' then exists (select 1 from public.vendors where id = p_source and firm_id = p_firm)
    when 'worker' then exists (select 1 from public.workers where id = p_source and firm_id = p_firm)
    when 'contractor' then exists (select 1 from public.contractors where id = p_source and firm_id = p_firm)
    when 'client' then exists (select 1 from public.projects where id = p_source and firm_id = p_firm)
    when 'cost_head' then exists (select 1 from public.cost_heads where id = p_source and firm_id = p_firm)
    else p_source is null and p_kind in ('bank', 'cash', 'sales', 'output_cgst', 'output_sgst', 'output_igst', 'input_cgst', 'input_sgst',
                                         'input_igst', 'round_off', 'wages', 'staff_advances', 'salary_deductions', 'chowk') end;
  if not coalesce(v_ok, false) or (v_name is not null and char_length(v_name) > 100) then
    raise exception 'invalid_input';
  end if;
  delete from public.tally_ledger_map where firm_id = p_firm and kind = p_kind and source_id is not distinct from p_source;
  if v_name is not null then
    insert into public.tally_ledger_map (firm_id, kind, source_id, ledger_name) values (p_firm, p_kind, p_source, v_name);
  end if;
end;
$$;

-- Logs an export; rows already logged for this voucher type are skipped. Returns {export_id, logged, skipped}.
create or replace function public.record_tally_export(p_firm uuid, p_type public.tally_voucher_type, p_from date, p_to date, p_items jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid;
  v_total int := jsonb_array_length(coalesce(p_items, '[]'::jsonb));
  v_logged int;
begin
  if not public.has_permission(p_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  if p_type is null or p_from is null or p_to is null or jsonb_typeof(coalesce(p_items, '[]'::jsonb)) <> 'array' then
    raise exception 'invalid_input';
  end if;
  insert into public.tally_exports (firm_id, voucher_type, from_date, to_date, exported_by)
  values (p_firm, p_type, p_from, p_to, auth.uid()) returning id into v_id;
  insert into public.tally_export_items (firm_id, export_id, voucher_type, source_table, source_id)
  select p_firm, v_id, p_type, i ->> 'source_table', (i ->> 'source_id')::uuid from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) i
  where i ->> 'source_table' in ('purchase_bills', 'sales_invoices', 'payments', 'expenses', 'client_receipts', 'salary_sheet_lines')
  on conflict (firm_id, voucher_type, source_table, source_id) do nothing;
  get diagnostics v_logged = row_count;
  update public.tally_exports set item_count = v_logged where id = v_id;
  return jsonb_build_object('export_id', v_id, 'logged', v_logged, 'skipped', v_total - v_logged);
end;
$$;

create or replace function public.list_tally_exports(p_firm uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_permission(p_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  return query select to_jsonb(e) || jsonb_build_object('by_name', (select full_name from public.profiles where id = e.exported_by))
  from public.tally_exports e where e.firm_id = p_firm order by e.created_at desc limit 200;
end;
$$;

grant execute on function public.tally_vouchers(uuid, public.tally_voucher_type, date, date, boolean) to authenticated;
grant execute on function public.list_tally_ledgers(uuid) to authenticated;
grant execute on function public.set_tally_ledger(uuid, text, uuid, text) to authenticated;
grant execute on function public.record_tally_export(uuid, public.tally_voucher_type, date, date, jsonb) to authenticated;
grant execute on function public.list_tally_exports(uuid) to authenticated;
