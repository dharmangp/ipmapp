-- Catalogue (add, edit, Excel import, duplicate merge), minimal vendors, firm stores.

-- True when another active item in the firm has the same name, brand, size and unit (case-insensitive).
create or replace function public.catalog_duplicate_exists(p_firm_id uuid, p_name text, p_brand text, p_size text,
                                                           p_unit text, p_except uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.catalog_items
    where firm_id = p_firm_id and active and id is distinct from p_except
      and lower(name) = lower(p_name) and lower(coalesce(brand, '')) = lower(coalesce(p_brand, ''))
      and lower(coalesce(size, '')) = lower(coalesce(p_size, '')) and lower(unit) = lower(p_unit));
$$;

-- p_item keys: id?, code, name, brand, size, colour, unit, category, default_rate_paise.
create or replace function public.upsert_catalog_item(p_firm_id uuid, p_item jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_item, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_unit text := trim(coalesce(v ->> 'unit', ''));
  v_brand text := nullif(trim(coalesce(v ->> 'brand', '')), '');
  v_size text := nullif(trim(coalesce(v ->> 'size', '')), '');
  v_rate bigint;
begin
  if not public.has_permission(p_firm_id, 'catalog.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  begin
    v_rate := nullif(v ->> 'default_rate_paise', '')::bigint;
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_name) not between 1 and 200 or char_length(v_unit) not between 1 and 20 or v_rate < 0
     or public.catalog_duplicate_exists(p_firm_id, v_name, v_brand, v_size, v_unit, v_id) then
    raise exception 'invalid_input';
  end if;

  if v_id is null then
    insert into public.catalog_items (firm_id, code, name, brand, size, colour, unit, category, default_rate_paise)
    values (p_firm_id, nullif(trim(coalesce(v ->> 'code', '')), ''), v_name, v_brand, v_size,
            nullif(trim(coalesce(v ->> 'colour', '')), ''), v_unit, nullif(trim(coalesce(v ->> 'category', '')), ''), v_rate)
    returning id into v_id;
  else
    update public.catalog_items
    set code = nullif(trim(coalesce(v ->> 'code', '')), ''), name = v_name, brand = v_brand, size = v_size,
        colour = nullif(trim(coalesce(v ->> 'colour', '')), ''), unit = v_unit,
        category = nullif(trim(coalesce(v ->> 'category', '')), ''), default_rate_paise = v_rate
    where id = v_id and firm_id = p_firm_id and active;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

-- Imports an array of item objects. Rows without a name or unit, and duplicates, are skipped.
create or replace function public.import_catalog_items(p_firm_id uuid, p_rows jsonb)
returns int language plpgsql security definer set search_path = ''
as $$
declare
  r jsonb;
  n int := 0;
begin
  if not public.has_permission(p_firm_id, 'catalog.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  if jsonb_typeof(p_rows) is distinct from 'array' then
    raise exception 'invalid_input';
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    begin
      perform public.upsert_catalog_item(p_firm_id, r - 'id');
      n := n + 1;
    exception when raise_exception then
      if sqlerrm <> 'invalid_input' then
        raise;
      end if;
    end;
  end loop;
  return n;
end;
$$;

-- Moves every reference from the merged items to the kept item, then deactivates the merged items.
create or replace function public.merge_catalog_items(p_keep_id uuid, p_merge_ids uuid[])
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid;
begin
  select firm_id into v_firm from public.catalog_items where id = p_keep_id and active;
  if v_firm is null then
    raise exception 'invalid_input';
  end if;
  if not public.has_permission(v_firm, 'catalog.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if coalesce(cardinality(p_merge_ids), 0) = 0 or p_keep_id = any (p_merge_ids)
     or (select count(*) from public.catalog_items where id = any (p_merge_ids) and firm_id = v_firm and active)
        <> (select count(distinct m) from unnest(p_merge_ids) m) then
    raise exception 'invalid_input';
  end if;

  update public.material_request_lines set item_id = p_keep_id where item_id = any (p_merge_ids);
  update public.stock_movements set item_id = p_keep_id where item_id = any (p_merge_ids);
  update public.stock_transfer_lines set item_id = p_keep_id where item_id = any (p_merge_ids);

  insert into public.stock_thresholds (firm_id, item_id, project_id, store_id, min_qty)
  select v_firm, p_keep_id, project_id, store_id, max(min_qty)
  from public.stock_thresholds where item_id = any (p_merge_ids)
  group by project_id, store_id
  on conflict (item_id, project_id, store_id) do update set min_qty = greatest(public.stock_thresholds.min_qty, excluded.min_qty);
  delete from public.stock_thresholds where item_id = any (p_merge_ids);

  insert into public.stock_watch (user_id, firm_id, item_id)
  select distinct user_id, v_firm, p_keep_id from public.stock_watch where item_id = any (p_merge_ids)
  on conflict do nothing;
  delete from public.stock_watch where item_id = any (p_merge_ids);

  update public.catalog_items set active = false, merged_into = p_keep_id where id = any (p_merge_ids);
end;
$$;

-- p_vendor keys: id?, name, phone, gstin.
create or replace function public.upsert_vendor(p_firm_id uuid, p_vendor jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_vendor, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_phone text := nullif(trim(coalesce(v ->> 'phone', '')), '');
  v_gstin text := nullif(upper(trim(coalesce(v ->> 'gstin', ''))), '');
begin
  if not (public.has_permission(p_firm_id, 'materials.buy') or public.has_permission(p_firm_id, 'catalog.manage')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;
  if v_gstin is not null and not public.is_valid_gstin(v_gstin) then
    raise exception 'invalid_gstin';
  end if;
  if v_phone is not null then
    v_phone := public.normalize_in_phone(v_phone);
  end if;
  if exists (select 1 from public.vendors where firm_id = p_firm_id and lower(name) = lower(v_name) and id is distinct from v_id) then
    raise exception 'invalid_input';
  end if;

  if v_id is null then
    insert into public.vendors (firm_id, name, phone, gstin) values (p_firm_id, v_name, v_phone, v_gstin)
    returning id into v_id;
  else
    update public.vendors set name = v_name, phone = v_phone, gstin = v_gstin where id = v_id and firm_id = p_firm_id;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

-- p_store keys: id?, name, address, lat, lng, geofence_m, active. Admin only.
create or replace function public.upsert_store(p_firm_id uuid, p_store jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_store, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_lat numeric;
  v_lng numeric;
  v_geo int;
  v_active boolean;
begin
  if not public.has_role(p_firm_id, '{admin}') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  begin
    v_lat := nullif(v ->> 'lat', '')::numeric;
    v_lng := nullif(v ->> 'lng', '')::numeric;
    v_geo := coalesce(nullif(v ->> 'geofence_m', '')::int, 70);
    v_active := coalesce((v ->> 'active')::boolean, true);
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_name) not between 2 and 120 or v_geo not between 20 and 1000
     or v_lat not between -90 and 90 or v_lng not between -180 and 180 then
    raise exception 'invalid_input';
  end if;

  if v_id is null then
    insert into public.stores (firm_id, name, address, lat, lng, geofence_m, active)
    values (p_firm_id, v_name, nullif(trim(coalesce(v ->> 'address', '')), ''), v_lat, v_lng, v_geo, v_active)
    returning id into v_id;
  else
    update public.stores
    set name = v_name, address = nullif(trim(coalesce(v ->> 'address', '')), ''), lat = v_lat, lng = v_lng,
        geofence_m = v_geo, active = v_active
    where id = v_id and firm_id = p_firm_id;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

grant execute on function public.upsert_catalog_item(uuid, jsonb) to authenticated;
grant execute on function public.import_catalog_items(uuid, jsonb) to authenticated;
grant execute on function public.merge_catalog_items(uuid, uuid[]) to authenticated;
grant execute on function public.upsert_vendor(uuid, jsonb) to authenticated;
grant execute on function public.upsert_store(uuid, jsonb) to authenticated;
