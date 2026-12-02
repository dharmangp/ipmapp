-- Stage 7B: running bills. Stage 5's save_invoice_draft becomes a rights wrapper around an internal writer that also
-- takes BOQ line references and refuses billing beyond measured quantity; create_running_bill uses the writer with
-- boq.manage or accounts.manage (issuing stays with accounts.manage).

-- The Stage 5 draft writer without the rights check (callers check), plus boq_line_id and the over-billing rule. Internal.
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

-- Redefined from Stage 5: the rights check, then the shared writer.
create or replace function public.save_invoice_draft(p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(public.try_uuid(coalesce(p, '{}') ->> 'project_id'));
begin
  if v_firm is null or not public.has_permission(v_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  return public.invoice_draft_write(p);
end;
$$;

-- A tax-invoice draft for measured, unbilled BOQ quantities. p: lines [{boq_line_id, qty, gst_rate?}].
create or replace function public.create_running_bill(p_project uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  v jsonb := coalesce(p, '{}');
  v_last public.sales_invoices;
  v_lines jsonb := '[]';
  r jsonb;
  bl public.boq_lines;
begin
  if v_firm is null or not public.can_view_project(p_project)
     or not (public.has_permission(v_firm, 'boq.manage') or public.has_permission(v_firm, 'accounts.manage')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if jsonb_typeof(coalesce(v -> 'lines', '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(v -> 'lines', '[]'::jsonb)) = 0 then
    raise exception 'invalid_input';
  end if;
  for r in select * from jsonb_array_elements(v -> 'lines') loop
    select * into bl from public.boq_lines where id = public.try_uuid(r ->> 'boq_line_id') and project_id = p_project;
    if bl.id is null then
      raise exception 'invalid_input';
    end if;
    v_lines := v_lines || jsonb_build_object('description', left(coalesce(bl.code || ' ', '') || bl.item || ' (BOQ)', 300),
      'qty', r -> 'qty', 'unit', bl.unit, 'rate_paise', bl.rate_paise, 'gst_rate', coalesce(r -> 'gst_rate', '18'::jsonb),
      'boq_line_id', bl.id);
  end loop;
  select * into v_last from public.sales_invoices where project_id = p_project and kind = 'tax_invoice' and status <> 'cancelled'
  order by created_at desc limit 1;
  return public.invoice_draft_write(jsonb_strip_nulls(jsonb_build_object('project_id', p_project, 'kind', 'tax_invoice',
    'client_name', v_last.client_name, 'client_gstin', v_last.client_gstin, 'client_address', v_last.client_address,
    'place_of_supply', v_last.place_of_supply, 'lines', v_lines)));
end;
$$;

create or replace function public.running_bill_lines(p_project uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
begin
  if v_firm is null or not (public.has_permission(v_firm, 'boq.manage') or public.has_permission(v_firm, 'accounts.manage')) then
    raise exception 'not_authorized';
  end if;
  return query select l from jsonb_array_elements(public.boq_summary(p_project) -> 'lines') l where (l ->> 'billable_qty')::numeric > 0;
end;
$$;

grant execute on function public.create_running_bill(uuid, jsonb) to authenticated;
grant execute on function public.running_bill_lines(uuid) to authenticated;
