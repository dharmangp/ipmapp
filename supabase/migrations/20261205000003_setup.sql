-- Stage 5: firm billing profile, cost heads, project budgets, vendor master, bank details and files.

-- p keys: legal_name, address, phone, email, gstin, state_code, bank_name, bank_account, bank_ifsc, upi_id,
-- logo_path, invoice_terms, expense_cap_paise. Keys left out keep their value; empty strings clear.
create or replace function public.update_firm_profile(p_firm uuid, p jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  f public.firms;
  v jsonb := coalesce(p, '{}');
  v_gstin text;
  v_state text;
  v_ifsc text;
  v_cap bigint;
begin
  if not public.has_permission(p_firm, 'firm.settings') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  select * into f from public.firms where id = p_firm for update;

  v_gstin := case when v ? 'gstin' then nullif(upper(trim(coalesce(v ->> 'gstin', ''))), '') else f.gstin end;
  v_state := case when v ? 'state_code' then nullif(trim(coalesce(v ->> 'state_code', '')), '') else f.state_code end;
  if v_gstin is not null and not public.is_valid_gstin(v_gstin) then
    raise exception 'invalid_gstin';
  end if;
  if v_gstin is not null and v_state is null then
    v_state := left(v_gstin, 2);
  end if;
  if v_state is not null and v_state !~ '^[0-9]{2}$' then
    raise exception 'invalid_input';
  end if;
  if v_gstin is not null and v_state <> left(v_gstin, 2) then
    raise exception 'invalid_gstin';
  end if;

  v_ifsc := case when v ? 'bank_ifsc' then nullif(upper(trim(coalesce(v ->> 'bank_ifsc', ''))), '') else f.bank_ifsc end;
  if v_ifsc is not null and v_ifsc !~ '^[A-Z]{4}0[A-Z0-9]{6}$' then
    raise exception 'invalid_input';
  end if;
  begin
    v_cap := case when v ? 'expense_cap_paise' then (v ->> 'expense_cap_paise')::bigint else f.expense_cap_paise end;
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_cap is not null and v_cap < 0 then
    raise exception 'invalid_input';
  end if;

  update public.firms set
    legal_name = case when v ? 'legal_name' then nullif(trim(coalesce(v ->> 'legal_name', '')), '') else legal_name end,
    address = case when v ? 'address' then nullif(trim(coalesce(v ->> 'address', '')), '') else address end,
    phone = case when v ? 'phone' then nullif(trim(coalesce(v ->> 'phone', '')), '') else phone end,
    email = case when v ? 'email' then nullif(trim(coalesce(v ->> 'email', '')), '') else email end,
    gstin = v_gstin,
    state_code = v_state,
    bank_name = case when v ? 'bank_name' then nullif(trim(coalesce(v ->> 'bank_name', '')), '') else bank_name end,
    bank_account = case when v ? 'bank_account' then nullif(trim(coalesce(v ->> 'bank_account', '')), '') else bank_account end,
    bank_ifsc = v_ifsc,
    upi_id = case when v ? 'upi_id' then nullif(trim(coalesce(v ->> 'upi_id', '')), '') else upi_id end,
    logo_path = case when v ? 'logo_path' then nullif(trim(coalesce(v ->> 'logo_path', '')), '') else logo_path end,
    invoice_terms = case when v ? 'invoice_terms' then nullif(trim(coalesce(v ->> 'invoice_terms', '')), '') else invoice_terms end,
    expense_cap_paise = v_cap
  where id = p_firm;
exception when check_violation then
  raise exception 'invalid_input';
end;
$$;

-- Any member reads the profile; bank fields only for those who see accounts.
create or replace function public.get_firm_profile(p_firm uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  f public.firms;
  v_bank boolean := public.can_view_accounts(p_firm);
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  select * into f from public.firms where id = p_firm;
  return jsonb_build_object(
    'id', f.id, 'name', f.name, 'legal_name', f.legal_name, 'address', f.address, 'phone', f.phone, 'email', f.email,
    'gstin', f.gstin, 'state_code', f.state_code, 'logo_path', f.logo_path, 'invoice_terms', f.invoice_terms,
    'expense_cap_paise', f.expense_cap_paise,
    'bank_name', case when v_bank then f.bank_name end,
    'bank_account', case when v_bank then f.bank_account end,
    'bank_ifsc', case when v_bank then f.bank_ifsc end,
    'upi_id', case when v_bank then f.upi_id end);
end;
$$;

-- p keys: id?, name, position, active. A head with a system key can be renamed but never switched off.
create or replace function public.upsert_cost_head(p_firm uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_active boolean;
  v_pos int;
  h public.cost_heads;
begin
  if not public.has_permission(p_firm, 'budgets.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  begin
    v_active := coalesce((v ->> 'active')::boolean, true);
    v_pos := (v ->> 'position')::int;
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_name) not between 2 and 60
     or exists (select 1 from public.cost_heads where firm_id = p_firm and lower(name) = lower(v_name) and id is distinct from v_id) then
    raise exception 'invalid_input';
  end if;
  if v_id is null then
    insert into public.cost_heads (firm_id, name, position, active)
    values (p_firm, v_name, coalesce(v_pos, (select coalesce(max(position), 0) + 1 from public.cost_heads where firm_id = p_firm)), v_active)
    returning id into v_id;
  else
    select * into h from public.cost_heads where id = v_id and firm_id = p_firm;
    if h.id is null or (h.system_key is not null and not v_active) then
      raise exception 'invalid_input';
    end if;
    update public.cost_heads set name = v_name, position = coalesce(v_pos, position), active = v_active where id = v_id;
  end if;
  return v_id;
end;
$$;

-- p_rows = {cost_head_id: amount_paise}. Heads sent are set (0 removes the row); heads not sent are unchanged.
create or replace function public.set_project_budgets(p_project uuid, p_rows jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
  r record;
  v_head uuid;
  v_amount bigint;
begin
  if v_firm is null or not public.has_permission(v_firm, 'budgets.manage') or not public.can_view_project(p_project) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if jsonb_typeof(coalesce(p_rows, '{}')) <> 'object' then
    raise exception 'invalid_input';
  end if;
  for r in select key, value from jsonb_each_text(p_rows) loop
    v_head := public.try_uuid(r.key);
    begin
      v_amount := r.value::bigint;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_head is null or v_amount < 0
       or not exists (select 1 from public.cost_heads where id = v_head and firm_id = v_firm) then
      raise exception 'invalid_input';
    end if;
    if v_amount = 0 then
      delete from public.project_budgets where project_id = p_project and cost_head_id = v_head;
    else
      insert into public.project_budgets (project_id, cost_head_id, firm_id, amount_paise, updated_by)
      values (p_project, v_head, v_firm, v_amount, auth.uid())
      on conflict (project_id, cost_head_id)
      do update set amount_paise = excluded.amount_paise, updated_by = excluded.updated_by, updated_at = now();
    end if;
  end loop;
end;
$$;

-- p_vendor keys: id?, name, phone, gstin, contact_name, email, address, state_code, credit_days, rating, active, notes.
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
    update public.vendors set name = v_name, phone = v_phone, gstin = v_gstin,
      contact_name = nullif(trim(coalesce(v ->> 'contact_name', '')), ''), email = nullif(trim(coalesce(v ->> 'email', '')), ''),
      address = nullif(trim(coalesce(v ->> 'address', '')), ''), state_code = v_state, credit_days = v_credit,
      rating = v_rating, active = v_active, notes = nullif(trim(coalesce(v ->> 'notes', '')), '')
    where id = v_id and firm_id = p_firm_id;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

-- p keys: bank_name, account_no, ifsc, upi_id.
create or replace function public.set_vendor_bank(p_vendor uuid, p jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid;
  v jsonb := coalesce(p, '{}');
  v_ifsc text := nullif(upper(trim(coalesce(v ->> 'ifsc', ''))), '');
begin
  select firm_id into v_firm from public.vendors where id = p_vendor;
  if v_firm is null or not public.has_permission(v_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if v_ifsc is not null and v_ifsc !~ '^[A-Z]{4}0[A-Z0-9]{6}$' then
    raise exception 'invalid_input';
  end if;
  insert into public.vendor_bank_details (vendor_id, firm_id, bank_name, account_no, ifsc, upi_id)
  values (p_vendor, v_firm, nullif(trim(coalesce(v ->> 'bank_name', '')), ''), nullif(trim(coalesce(v ->> 'account_no', '')), ''),
          v_ifsc, nullif(trim(coalesce(v ->> 'upi_id', '')), ''))
  on conflict (vendor_id) do update set bank_name = excluded.bank_name, account_no = excluded.account_no,
    ifsc = excluded.ifsc, upi_id = excluded.upi_id, updated_at = now();
end;
$$;

-- Records an uploaded vendor document; the object must exist under {firm}/vendors/{vendor}/.
create or replace function public.add_vendor_file(p_vendor uuid, p_path text, p_name text, p_mime text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid;
  v_id uuid;
begin
  select firm_id into v_firm from public.vendors where id = p_vendor;
  if v_firm is null or not (public.has_permission(v_firm, 'catalog.manage') or public.has_permission(v_firm, 'accounts.manage')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if p_path is null or p_path not like v_firm::text || '/vendors/' || p_vendor::text || '/%'
     or not exists (select 1 from storage.objects where bucket_id = 'project-files' and name = p_path)
     or char_length(coalesce(trim(p_name), '')) not between 1 and 200 then
    raise exception 'invalid_input';
  end if;
  insert into public.vendor_files (firm_id, vendor_id, path, name, mime, created_by)
  values (v_firm, p_vendor, p_path, trim(p_name), p_mime, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- Outstanding is filled in by the bills migration; null for people who don't see accounts.
create or replace function public.list_vendors(p_firm uuid)
returns table (id uuid, name text, phone text, gstin text, state_code text, credit_days int, rating smallint, active boolean,
               outstanding_paise bigint)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_core_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select v.id, v.name, v.phone, v.gstin, v.state_code, v.credit_days, v.rating, v.active,
         case when public.can_view_accounts(p_firm) then 0::bigint end
  from public.vendors v where v.firm_id = p_firm order by lower(v.name);
end;
$$;

grant execute on function public.update_firm_profile(uuid, jsonb) to authenticated;
grant execute on function public.get_firm_profile(uuid) to authenticated;
grant execute on function public.upsert_cost_head(uuid, jsonb) to authenticated;
grant execute on function public.set_project_budgets(uuid, jsonb) to authenticated;
grant execute on function public.upsert_vendor(uuid, jsonb) to authenticated;
grant execute on function public.set_vendor_bank(uuid, jsonb) to authenticated;
grant execute on function public.add_vendor_file(uuid, text, text, text) to authenticated;
grant execute on function public.list_vendors(uuid) to authenticated;
