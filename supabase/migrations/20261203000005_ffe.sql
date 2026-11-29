-- FF&E schedule: room-by-room lines, manual status moves, one-step ordering of approved bought lines
-- (a draft material request), Excel import and the budget vs actual summary. Deliveries set 'delivered'
-- (see record_delivery).

create or replace function public.can_edit_ffe(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select public.can_view_project(p_project_id)
     and (public.can_manage_project(p_project_id)
          or public.has_permission(public.project_firm(p_project_id), 'ffe.manage'));
$$;

-- p_item keys: id?, room, name, category, size, material, finish, colour_code, brand, model, qty, unit,
-- image_path, supply_mode, vendor_id, budget_rate_paise, actual_rate_paise, notes, activity_ids.
create or replace function public.upsert_ffe_item(p_project_id uuid, p_item jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p_item, '{}');
  v_firm uuid := public.project_firm(p_project_id);
  v_id uuid := public.try_uuid(v ->> 'id');
  v_room text := trim(coalesce(v ->> 'room', ''));
  v_name text := trim(coalesce(v ->> 'name', ''));
  v_cat public.ffe_category;
  v_mode public.ffe_supply_mode;
  v_qty numeric;
  v_budget bigint;
  v_actual bigint;
  v_vendor uuid := public.try_uuid(v ->> 'vendor_id');
  v_image text := nullif(trim(coalesce(v ->> 'image_path', '')), '');
  v_acts uuid[];
begin
  if v_firm is null or not public.can_edit_ffe(p_project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  begin
    v_cat := coalesce(nullif(v ->> 'category', ''), 'furniture')::public.ffe_category;
    v_mode := coalesce(nullif(v ->> 'supply_mode', ''), 'bought')::public.ffe_supply_mode;
    v_qty := coalesce(nullif(v ->> 'qty', '')::numeric, 1);
    v_budget := nullif(v ->> 'budget_rate_paise', '')::bigint;
    v_actual := nullif(v ->> 'actual_rate_paise', '')::bigint;
    v_acts := coalesce((select array_agg(x::uuid) from jsonb_array_elements_text(coalesce(v -> 'activity_ids', '[]')) x), '{}');
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_room) not between 1 and 120 or char_length(v_name) not between 1 and 200 or v_qty <= 0
     or v_budget < 0 or v_actual < 0
     or (v_vendor is not null and not exists (select 1 from public.vendors where id = v_vendor and firm_id = v_firm))
     or (v_image is not null and left(v_image, char_length(v_firm::text || '/projects/' || p_project_id::text || '/'))
                                 <> v_firm::text || '/projects/' || p_project_id::text || '/')
     or (select count(*) from public.activities where id = any (v_acts) and project_id = p_project_id)
        <> cardinality(array(select distinct unnest(v_acts))) then
    raise exception 'invalid_input';
  end if;

  if v_id is null then
    insert into public.ffe_items (firm_id, project_id, room, name, category, size, material, finish, colour_code, brand,
                                  model, qty, unit, image_path, supply_mode, vendor_id, budget_rate_paise,
                                  actual_rate_paise, notes, position)
    values (v_firm, p_project_id, v_room, v_name, v_cat, nullif(trim(coalesce(v ->> 'size', '')), ''),
            nullif(trim(coalesce(v ->> 'material', '')), ''), nullif(trim(coalesce(v ->> 'finish', '')), ''),
            nullif(trim(coalesce(v ->> 'colour_code', '')), ''), nullif(trim(coalesce(v ->> 'brand', '')), ''),
            nullif(trim(coalesce(v ->> 'model', '')), ''), v_qty, coalesce(nullif(trim(coalesce(v ->> 'unit', '')), ''), 'nos'),
            v_image, v_mode, v_vendor, v_budget, v_actual, nullif(trim(coalesce(v ->> 'notes', '')), ''),
            coalesce((select max(position) from public.ffe_items where project_id = p_project_id), 0) + 1)
    returning id into v_id;
  else
    update public.ffe_items
    set room = v_room, name = v_name, category = v_cat, size = nullif(trim(coalesce(v ->> 'size', '')), ''),
        material = nullif(trim(coalesce(v ->> 'material', '')), ''), finish = nullif(trim(coalesce(v ->> 'finish', '')), ''),
        colour_code = nullif(trim(coalesce(v ->> 'colour_code', '')), ''), brand = nullif(trim(coalesce(v ->> 'brand', '')), ''),
        model = nullif(trim(coalesce(v ->> 'model', '')), ''), qty = v_qty,
        unit = coalesce(nullif(trim(coalesce(v ->> 'unit', '')), ''), 'nos'), image_path = v_image, supply_mode = v_mode,
        vendor_id = v_vendor, budget_rate_paise = v_budget, actual_rate_paise = v_actual,
        notes = nullif(trim(coalesce(v ->> 'notes', '')), ''), updated_at = now()
    where id = v_id and project_id = p_project_id;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;

  delete from public.ffe_item_activities where ffe_item_id = v_id;
  insert into public.ffe_item_activities (ffe_item_id, activity_id, firm_id, project_id)
  select distinct v_id, a, v_firm, p_project_id from unnest(v_acts) a;
  return v_id;
end;
$$;

create or replace function public.delete_ffe_item(p_item_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  f public.ffe_items;
begin
  select * into f from public.ffe_items where id = p_item_id for update;
  if f.id is null or not public.can_edit_ffe(f.project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(f.firm_id, false);
  if f.status in ('ordered', 'delivered', 'installed') then
    raise exception 'invalid_state';
  end if;
  delete from public.ffe_items where id = f.id;
end;
$$;

-- Manual moves: between specified / awaiting_approval / approved, and delivered → installed.
-- 'ordered' and 'delivered' come only from ordering and deliveries.
create or replace function public.set_ffe_status(p_item_id uuid, p_status public.ffe_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  f public.ffe_items;
begin
  select * into f from public.ffe_items where id = p_item_id for update;
  if f.id is null or not public.can_edit_ffe(f.project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(f.firm_id, false);
  if p_status is null or p_status in ('ordered', 'delivered') then
    raise exception 'invalid_input';
  end if;
  if not ((f.status in ('specified', 'awaiting_approval', 'approved') and p_status in ('specified', 'awaiting_approval', 'approved'))
          or (f.status = 'delivered' and p_status = 'installed')) then
    raise exception 'invalid_state';
  end if;
  update public.ffe_items set status = p_status, updated_at = now() where id = f.id;
end;
$$;

-- Imports mapped spreadsheet rows. Rows without a room or name are skipped; an unknown category becomes
-- furniture and an unknown supply mode becomes bought.
create or replace function public.import_ffe_items(p_project_id uuid, p_rows jsonb)
returns int language plpgsql security definer set search_path = ''
as $$
declare
  r jsonb;
  n int := 0;
  v_row jsonb;
begin
  if not public.can_edit_ffe(p_project_id) then
    raise exception 'not_authorized';
  end if;
  if jsonb_typeof(p_rows) is distinct from 'array' then
    raise exception 'invalid_input';
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    if char_length(trim(coalesce(r ->> 'room', ''))) = 0 or char_length(trim(coalesce(r ->> 'name', ''))) = 0 then
      continue;
    end if;
    v_row := (r - 'id' - 'activity_ids' - 'image_path' - 'vendor_id' - 'actual_rate_paise')
      || jsonb_build_object(
           'category', case when lower(trim(coalesce(r ->> 'category', ''))) in
                              (select e::text from unnest(enum_range(null::public.ffe_category)) e)
                            then lower(trim(r ->> 'category')) else 'furniture' end,
           'supply_mode', case when lower(trim(coalesce(r ->> 'supply_mode', ''))) in ('in_house', 'bought', 'client_supplied')
                               then lower(trim(r ->> 'supply_mode')) else 'bought' end,
           'qty', case when coalesce(r ->> 'qty', '') ~ '^\s*[0-9]+(\.[0-9]+)?\s*$' and (r ->> 'qty')::numeric > 0
                       then trim(r ->> 'qty') else '1' end,
           'budget_rate_paise', case when coalesce(r ->> 'budget_rate_paise', '') ~ '^\s*[0-9]+\s*$'
                                     then trim(r ->> 'budget_rate_paise') end);
    perform public.upsert_ffe_item(p_project_id, v_row);
    n := n + 1;
  end loop;
  return n;
end;
$$;

-- Orders approved bought lines in one step: one draft material request at the project.
create or replace function public.order_ffe_items(p_item_ids uuid[], p_urgency public.request_urgency default 'normal')
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid;
  v_firm uuid;
  f public.ffe_items;
  v_item uuid;
  v_lines jsonb := '[]';
  v_req uuid;
begin
  if coalesce(cardinality(p_item_ids), 0) = 0
     or (select count(distinct project_id) from public.ffe_items where id = any (p_item_ids)) <> 1
     or (select count(*) from public.ffe_items where id = any (p_item_ids))
        <> (select count(distinct x) from unnest(p_item_ids) x) then
    raise exception 'invalid_input';
  end if;
  select project_id, firm_id into v_project, v_firm from public.ffe_items where id = p_item_ids[1];
  if not public.can_edit_ffe(v_project) or not public.has_permission(v_firm, 'materials.request') then
    raise exception 'not_authorized';
  end if;
  perform 1 from public.ffe_items where id = any (p_item_ids) for update;
  if exists (select 1 from public.ffe_items where id = any (p_item_ids) and (supply_mode <> 'bought' or status <> 'approved')) then
    raise exception 'invalid_state';
  end if;

  for f in select * from public.ffe_items where id = any (p_item_ids) order by room, position loop
    select id into v_item from public.catalog_items
    where firm_id = v_firm and active and lower(name) = lower(f.name) and lower(coalesce(brand, '')) = lower(coalesce(f.brand, ''))
      and lower(coalesce(size, '')) = lower(coalesce(f.size, '')) and lower(unit) = lower(f.unit)
    limit 1;
    if v_item is null then
      insert into public.catalog_items (firm_id, code, name, brand, size, colour, unit, category, default_rate_paise)
      values (v_firm, 'FFE-' || upper(left(replace(f.id::text, '-', ''), 4)), f.name, f.brand, f.size, f.colour_code,
              f.unit, f.category::text, f.budget_rate_paise)
      returning id into v_item;
    end if;
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'item_id', v_item, 'qty', f.qty, 'rate_paise', coalesce(f.budget_rate_paise, 0), 'ffe_item_id', f.id));
    v_item := null;
  end loop;

  v_req := public.create_material_request(v_firm, jsonb_build_object('project_id', v_project), 'standard',
                                          coalesce(p_urgency, 'normal'), v_lines, 'FF&E order');
  update public.ffe_items set status = 'ordered', updated_at = now() where id = any (p_item_ids);
  return v_req;
end;
$$;

-- Lines with vendor name, linked activities and the latest material request for each line.
create or replace function public.list_ffe(p_project_id uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(f) || jsonb_build_object(
    'vendor_name', (select name from public.vendors where id = f.vendor_id),
    'activity_ids', coalesce((select jsonb_agg(a.activity_id) from public.ffe_item_activities a where a.ffe_item_id = f.id), '[]'),
    'request_id', lr.request_id, 'request_number', lr.number)
  from public.ffe_items f
  left join lateral (
    select l.request_id, r.number from public.material_request_lines l join public.material_requests r on r.id = l.request_id
    where l.ffe_item_id = f.id order by r.created_at desc limit 1) lr on true
  where f.project_id = p_project_id
  order by f.room, f.position;
end;
$$;

-- Budget = qty × budget rate. Actual = qty × actual rate, falling back to the latest delivered request line's rate.
create or replace function public.ffe_summary(p_project_id uuid)
returns table (room text, category public.ffe_category, items int, budget_paise bigint, actual_paise bigint)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select f.room, f.category, count(*)::int,
    coalesce(round(sum(f.qty * f.budget_rate_paise)), 0)::bigint,
    coalesce(round(sum(f.qty * coalesce(f.actual_rate_paise, d.rate_paise))), 0)::bigint
  from public.ffe_items f
  left join lateral (
    select l.rate_paise from public.material_request_lines l join public.material_requests r on r.id = l.request_id
    where l.ffe_item_id = f.id and coalesce(l.delivered_qty, 0) > 0
    order by r.delivered_at desc nulls last limit 1) d on true
  where f.project_id = p_project_id
  group by f.room, f.category
  order by f.room, f.category;
end;
$$;

grant execute on function public.can_edit_ffe(uuid) to authenticated;
grant execute on function public.upsert_ffe_item(uuid, jsonb) to authenticated;
grant execute on function public.delete_ffe_item(uuid) to authenticated;
grant execute on function public.set_ffe_status(uuid, public.ffe_status) to authenticated;
grant execute on function public.import_ffe_items(uuid, jsonb) to authenticated;
grant execute on function public.order_ffe_items(uuid[], public.request_urgency) to authenticated;
grant execute on function public.list_ffe(uuid) to authenticated;
grant execute on function public.ffe_summary(uuid) to authenticated;
