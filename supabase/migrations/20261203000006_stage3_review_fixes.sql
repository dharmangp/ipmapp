-- Stage 3 review fixes.
-- 1. Rates (request lines, totals, FF&E budget/actual, catalogue defaults) only for rates.view holders, and for
--    the requester on their own request; never for free roles. Editors who can't see rates keep existing rates.
-- 2. FF&E lines go back to Approved when their request is cancelled or rejected, or the line is dropped from it.
-- 3. In-house and client-supplied FF&E lines can be marked Delivered and Installed by hand.
-- 4. A catalogue item's unit is fixed once the item is in use, and items with different units can't be merged.

create or replace function public.can_view_request_rates(p_request_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select not public.caller_is_free_role(r.firm_id)
       and (public.has_permission(r.firm_id, 'rates.view') or r.requested_by = auth.uid())
    from public.material_requests r where r.id = p_request_id), false);
$$;

create or replace function public.can_view_ffe_rates(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select public.can_edit_ffe(p_project_id)
      or (not public.caller_is_free_role(public.project_firm(p_project_id))
          and public.has_permission(public.project_firm(p_project_id), 'rates.view'));
$$;

-- Ordered FF&E lines that no live request line links any more go back to Approved. Internal.
create or replace function public.release_ffe_items(p_ids uuid[])
returns void language sql security definer set search_path = ''
as $$
  update public.ffe_items f set status = 'approved', updated_at = now()
  where f.id = any (p_ids) and f.status = 'ordered'
    and not exists (select 1 from public.material_request_lines l join public.material_requests r on r.id = l.request_id
                    where l.ffe_item_id = f.id and r.status not in ('cancelled', 'rejected'));
$$;

drop policy material_request_lines_select on public.material_request_lines;
create policy material_request_lines_select on public.material_request_lines for select to authenticated
  using (public.can_view_request(request_id) and public.can_view_request_rates(request_id));

create or replace function public.is_core_member(p_firm_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select public.is_firm_member(p_firm_id) and not public.caller_is_free_role(p_firm_id) $$;

drop policy catalog_items_select on public.catalog_items;
create policy catalog_items_select on public.catalog_items for select to authenticated
  using (public.is_core_member(firm_id));

drop policy ffe_items_select on public.ffe_items;
create policy ffe_items_select on public.ffe_items for select to authenticated
  using (public.can_view_project(project_id) and public.can_view_ffe_rates(project_id));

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
    if exists (select 1 from public.catalog_items where id = v_id and firm_id = p_firm_id and lower(unit) <> lower(v_unit))
       and (exists (select 1 from public.material_request_lines where item_id = v_id)
            or exists (select 1 from public.stock_movements where item_id = v_id)
            or exists (select 1 from public.stock_transfer_lines where item_id = v_id)
            or exists (select 1 from public.stock_thresholds where item_id = v_id)) then
      raise exception 'invalid_input'; -- the unit gives existing quantities their meaning
    end if;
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
        <> (select count(distinct m) from unnest(p_merge_ids) m)
     or exists (select 1 from public.catalog_items a, public.catalog_items k
                where a.id = any (p_merge_ids) and k.id = p_keep_id and lower(a.unit) <> lower(k.unit)) then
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

create or replace function public.replace_request_lines(p_req public.material_requests, p_lines jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  l jsonb;
  i int := 0;
  v_item uuid;
  v_qty numeric;
  v_rate bigint;
  v_issued uuid;
  v_ffe uuid;
  v_see_rates boolean := public.can_view_request_rates(p_req.id);
  v_old_rates jsonb := coalesce((select jsonb_object_agg(item_id::text, rate_paise)
                                 from (select distinct on (item_id) item_id, rate_paise from public.material_request_lines
                                       where request_id = p_req.id order by item_id, position) o), '{}');
  v_old_ffe uuid[] := array(select ffe_item_id from public.material_request_lines
                            where request_id = p_req.id and ffe_item_id is not null);
begin
  if jsonb_typeof(coalesce(p_lines, '[]')) <> 'array' then
    raise exception 'invalid_input';
  end if;
  delete from public.material_request_lines where request_id = p_req.id;
  for l in select * from jsonb_array_elements(coalesce(p_lines, '[]')) loop
    i := i + 1;
    begin
      v_item := public.try_uuid(l ->> 'item_id');
      v_qty := (l ->> 'qty')::numeric;
      v_rate := coalesce(nullif(l ->> 'rate_paise', '')::bigint, 0);
    exception when others then
      raise exception 'invalid_input';
    end;
    if not v_see_rates then
      v_rate := coalesce((v_old_rates ->> v_item::text)::bigint,
                         (select default_rate_paise from public.catalog_items where id = v_item), 0);
    end if;
    v_issued := public.try_uuid(l ->> 'issued_to');
    v_ffe := public.try_uuid(l ->> 'ffe_item_id');
    if v_qty is null or v_qty <= 0 or v_rate < 0
       or not exists (select 1 from public.catalog_items where id = v_item and firm_id = p_req.firm_id and active)
       or (v_issued is not null and not exists (select 1 from public.firm_memberships
                                                where firm_id = p_req.firm_id and user_id = v_issued and status = 'active'))
       or (v_ffe is not null and not exists (select 1 from public.ffe_items where id = v_ffe and project_id = p_req.project_id)) then
      raise exception 'invalid_input';
    end if;
    insert into public.material_request_lines (firm_id, request_id, position, item_id, qty, rate_paise, issued_to, ffe_item_id)
    values (p_req.firm_id, p_req.id, i, v_item, v_qty, v_rate, v_issued, v_ffe);
  end loop;
  perform public.release_ffe_items(v_old_ffe);
end;
$$;

create or replace function public.reject_request(p_request_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{pending_approval}', 'approve');
begin
  if char_length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'invalid_input';
  end if;
  update public.material_requests set status = 'rejected', rejection_reason = trim(p_reason), updated_at = now() where id = r.id;
  perform public.release_ffe_items(array(select ffe_item_id from public.material_request_lines
                                         where request_id = r.id and ffe_item_id is not null));
end;
$$;

create or replace function public.cancel_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_status public.material_request_status;
  r public.material_requests;
begin
  select status into v_status from public.material_requests where id = p_request_id;
  r := public.lock_request_for(p_request_id, '{draft,pending_approval,approved,waiting_delivery}',
                               case when v_status in ('draft', 'pending_approval') then 'cancel_early' else 'cancel_late' end);
  update public.material_requests set status = 'cancelled', updated_at = now() where id = r.id;
  perform public.release_ffe_items(array(select ffe_item_id from public.material_request_lines
                                         where request_id = r.id and ffe_item_id is not null));
end;
$$;

create or replace function public.list_material_requests(p_firm_id uuid, p_filter text)
returns table (id uuid, number int, status public.material_request_status, kind public.request_kind,
               urgency public.request_urgency, project_id uuid, project_name text, store_id uuid, store_name text,
               requested_by_name text, line_count int, total_paise bigint, created_at timestamptz,
               updated_at timestamptz, waiting_days int)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_approve boolean := public.has_permission(p_firm_id, 'approvals.approve');
  v_buy boolean := public.has_permission(p_firm_id, 'materials.buy');
begin
  if not public.is_firm_member(p_firm_id) then
    raise exception 'not_authorized';
  end if;
  if p_filter is null or p_filter not in ('mine', 'to_approve', 'to_buy', 'deliveries', 'all') then
    raise exception 'invalid_input';
  end if;
  return query
  select r.id, r.number, r.status, r.kind, r.urgency, r.project_id, p.name, r.store_id, s.name, pr.full_name,
    (select count(*)::int from public.material_request_lines l where l.request_id = r.id),
    case when public.can_view_request_rates(r.id) then
      (select coalesce(round(sum(l.qty * l.rate_paise)), 0)::bigint from public.material_request_lines l where l.request_id = r.id)
    end,
    r.created_at, r.updated_at,
    case when r.status = 'pending_approval'
         then floor(extract(epoch from now() - coalesce(r.submitted_at, r.created_at)) / 86400)::int else 0 end
  from public.material_requests r
  left join public.projects p on p.id = r.project_id
  left join public.stores s on s.id = r.store_id
  left join public.profiles pr on pr.id = r.requested_by
  where r.firm_id = p_firm_id and public.can_view_request(r.id)
    and case p_filter
      when 'mine' then r.requested_by = auth.uid()
      when 'to_approve' then v_approve and r.status = 'pending_approval'
      when 'to_buy' then v_buy and r.status in ('approved', 'waiting_delivery')
      when 'deliveries' then r.rider_id = auth.uid() and r.status in ('waiting_delivery', 'picked_up')
      else true
    end
  order by r.created_at desc, r.number desc;
end;
$$;

create or replace function public.get_material_request(p_request_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  r public.material_requests;
  s text;
  v_rates boolean;
begin
  select * into r from public.material_requests where id = p_request_id;
  if r.id is null or not public.can_view_request(r.id) then
    raise exception 'not_authorized';
  end if;
  s := r.status::text;
  v_rates := public.can_view_request_rates(r.id);
  return to_jsonb(r) || jsonb_build_object(
    'project_name', (select name from public.projects where id = r.project_id),
    'store_name', (select name from public.stores where id = r.store_id),
    'requested_by_name', (select full_name from public.profiles where id = r.requested_by),
    'rider_name', (select full_name from public.profiles where id = r.rider_id),
    'can_view_rates', v_rates,
    'parent_number', (select number from public.material_requests where id = r.parent_request_id),
    'lines', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', l.id, 'position', l.position, 'item_id', l.item_id, 'item_name', i.name, 'unit', i.unit,
        'brand', i.brand, 'size', i.size, 'qty', l.qty, 'rate_paise', case when v_rates then l.rate_paise end, 'rate_status', l.rate_status,
        'vendor_id', l.vendor_id, 'vendor_name', v.name, 'issued_to', l.issued_to, 'delivered_qty', l.delivered_qty,
        'unavailable', l.unavailable, 'ffe_item_id', l.ffe_item_id) order by l.position)
      from public.material_request_lines l
      join public.catalog_items i on i.id = l.item_id
      left join public.vendors v on v.id = l.vendor_id
      where l.request_id = r.id), '[]'),
    'files', coalesce((
      select jsonb_agg(jsonb_build_object('id', f.id, 'kind', f.kind, 'path', f.path, 'name', f.name, 'mime', f.mime,
                                          'size_bytes', f.size_bytes, 'created_at', f.created_at) order by f.created_at)
      from public.material_request_files f where f.request_id = r.id), '[]'),
    'can', jsonb_build_object(
      'edit', (s = 'draft' and public.request_role_can(r, 'edit_draft'))
              or (s = 'pending_approval' and public.request_role_can(r, 'edit_pending')),
      'submit', s = 'draft' and public.request_role_can(r, 'submit'),
      'approve', s = 'pending_approval' and public.request_role_can(r, 'approve'),
      'buy', s = 'approved' and public.request_role_can(r, 'buy'),
      'pickup', s = 'waiting_delivery' and public.request_role_can(r, 'rider'),
      'deliver', s in ('approved', 'waiting_delivery', 'picked_up') and public.request_role_can(r, 'rider'),
      'bill', s = 'delivered_bill_pending' and public.request_role_can(r, 'rider'),
      'verify', s in ('delivered_bill_pending', 'delivered_bill_uploaded') and public.request_role_can(r, 'verify'),
      'cancel', (s in ('draft', 'pending_approval') and public.request_role_can(r, 'cancel_early'))
                or (s in ('approved', 'waiting_delivery') and public.request_role_can(r, 'cancel_late'))));
end;
$$;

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
  if p_status is null or p_status = 'ordered' or (p_status = 'delivered' and f.supply_mode = 'bought') then
    raise exception 'invalid_input';
  end if;
  if not ((f.status in ('specified', 'awaiting_approval', 'approved') and p_status in ('specified', 'awaiting_approval', 'approved'))
          or (f.status = 'delivered' and p_status = 'installed')
          or (f.supply_mode <> 'bought' and f.status = 'approved' and p_status = 'delivered')) then
    raise exception 'invalid_state';
  end if;
  update public.ffe_items set status = p_status, updated_at = now() where id = f.id;
end;
$$;

create or replace function public.list_ffe(p_project_id uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_rates boolean := public.can_view_ffe_rates(p_project_id);
begin
  if not public.can_view_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(f) || jsonb_build_object(
    'vendor_name', (select name from public.vendors where id = f.vendor_id),
    'activity_ids', coalesce((select jsonb_agg(a.activity_id) from public.ffe_item_activities a where a.ffe_item_id = f.id), '[]'),
    'request_id', lr.request_id, 'request_number', lr.number, 'can_view_rates', v_rates)
    || case when v_rates then '{}'::jsonb else jsonb_build_object('budget_rate_paise', null, 'actual_rate_paise', null) end
  from public.ffe_items f
  left join lateral (
    select l.request_id, r.number from public.material_request_lines l join public.material_requests r on r.id = l.request_id
    where l.ffe_item_id = f.id order by r.created_at desc limit 1) lr on true
  where f.project_id = p_project_id
  order by f.room, f.position;
end;
$$;

create or replace function public.ffe_summary(p_project_id uuid)
returns table (room text, category public.ffe_category, items int, budget_paise bigint, actual_paise bigint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_rates boolean := public.can_view_ffe_rates(p_project_id);
begin
  if not public.can_view_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select f.room, f.category, count(*)::int,
    case when v_rates then coalesce(round(sum(f.qty * f.budget_rate_paise)), 0)::bigint end,
    case when v_rates then coalesce(round(sum(f.qty * coalesce(f.actual_rate_paise, d.rate_paise))), 0)::bigint end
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


grant execute on function public.can_view_request_rates(uuid) to authenticated;
grant execute on function public.can_view_ffe_rates(uuid) to authenticated;
grant execute on function public.is_core_member(uuid) to authenticated;
