-- Stock computed from movements: levels, per-item timeline, adjustments, transfers, thresholds,
-- watchlist, low stock and most-ordered suggestions.

-- Insertion order, so movements made in one transaction still have a stable timeline order.
alter table public.stock_movements add column seq bigint generated always as identity;
create index stock_movements_seq_idx on public.stock_movements (item_id, seq);

create or replace function public.location_name(p_project_id uuid, p_store_id uuid)
returns text language sql stable security definer set search_path = ''
as $$
  select coalesce((select name from public.projects where id = p_project_id), (select name from public.stores where id = p_store_id));
$$;

create or replace function public.stock_qty(p_item_id uuid, p_project_id uuid, p_store_id uuid)
returns numeric language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(qty), 0) from public.stock_movements
  where item_id = p_item_id and project_id is not distinct from p_project_id and store_id is not distinct from p_store_id;
$$;

-- Parses a location the caller can see; raises otherwise. Internal.
create or replace function public.visible_location(p_location jsonb, out project_id uuid, out store_id uuid, out firm_id uuid)
language plpgsql stable security definer set search_path = ''
as $$
begin
  select l.project_id, l.store_id, l.firm_id into project_id, store_id, firm_id from public.parse_location(p_location) l;
  if firm_id is null then
    raise exception 'invalid_input';
  end if;
  if not public.can_view_location(project_id, store_id) then
    raise exception 'not_authorized';
  end if;
end;
$$;

create or replace function public.stock_levels(p_location jsonb)
returns table (item_id uuid, name text, unit text, qty numeric, min_qty numeric, low boolean)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v record;
begin
  select * into v from public.visible_location(p_location);
  return query
  with items as (
    select m.item_id from public.stock_movements m
    where m.project_id is not distinct from v.project_id and m.store_id is not distinct from v.store_id
    union
    select t.item_id from public.stock_thresholds t
    where t.project_id is not distinct from v.project_id and t.store_id is not distinct from v.store_id)
  select i.id, i.name, i.unit, q.qty, t.min_qty, (t.min_qty is not null and q.qty < t.min_qty)
  from items x
  join public.catalog_items i on i.id = x.item_id
  cross join lateral (select public.stock_qty(i.id, v.project_id, v.store_id) as qty) q
  left join public.stock_thresholds t on t.item_id = i.id
    and t.project_id is not distinct from v.project_id and t.store_id is not distinct from v.store_id
  where q.qty <> 0 or t.min_qty is not null
  order by i.name;
end;
$$;

create or replace function public.item_timeline(p_item_id uuid, p_location jsonb)
returns table (at timestamptz, kind public.stock_move_kind, qty numeric, balance numeric, reason text, ref text, by_name text)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v record;
begin
  select * into v from public.visible_location(p_location);
  return query
  select m.created_at, m.kind, m.qty, sum(m.qty) over (order by m.seq), m.reason,
    coalesce('MR-' || lpad(r.number::text, 4, '0'), 'TR-' || lpad(t.number::text, 4, '0')), pr.full_name
  from public.stock_movements m
  left join public.material_requests r on r.id = m.request_id
  left join public.stock_transfers t on t.id = m.transfer_id
  left join public.profiles pr on pr.id = m.created_by
  where m.item_id = p_item_id and m.project_id is not distinct from v.project_id and m.store_id is not distinct from v.store_id
  order by m.seq desc;
end;
$$;

-- p_kind: adjustment (signed qty), disposal (positive, stored negative) or return_in (positive). Reason required.
create or replace function public.adjust_stock(p_location jsonb, p_item_id uuid, p_kind public.stock_move_kind,
                                               p_qty numeric, p_reason text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v record;
  v_qty numeric;
  v_id uuid;
begin
  select * into v from public.visible_location(p_location);
  if not public.has_permission(v.firm_id, 'stock.adjust') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v.firm_id, false);
  if p_kind is null or p_kind not in ('adjustment', 'disposal', 'return_in') or coalesce(p_qty, 0) = 0
     or (p_kind <> 'adjustment' and p_qty < 0) or char_length(trim(coalesce(p_reason, ''))) = 0
     or not exists (select 1 from public.catalog_items where id = p_item_id and firm_id = v.firm_id) then
    raise exception 'invalid_input';
  end if;
  v_qty := case when p_kind = 'disposal' then -p_qty else p_qty end;
  perform 1 from public.firms where id = v.firm_id for update; -- serialise stock-reducing writes
  if v_qty < 0 and public.stock_qty(p_item_id, v.project_id, v.store_id) + v_qty < 0 then
    raise exception 'insufficient_stock';
  end if;
  insert into public.stock_movements (firm_id, item_id, project_id, store_id, qty, kind, reason, created_by)
  values (v.firm_id, p_item_id, v.project_id, v.store_id, v_qty, p_kind, trim(p_reason), auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.create_transfer(p_firm_id uuid, p_from jsonb, p_to jsonb, p_lines jsonb, p_notes text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  f record;
  t record;
  l jsonb;
  v_item uuid;
  v_qty numeric;
  v_id uuid;
begin
  select * into f from public.visible_location(p_from);
  select * into t from public.visible_location(p_to);
  if f.firm_id <> p_firm_id or t.firm_id <> p_firm_id
     or (f.project_id is not distinct from t.project_id and f.store_id is not distinct from t.store_id)
     or jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'invalid_input';
  end if;
  if not (public.has_permission(p_firm_id, 'materials.request') or public.has_permission(p_firm_id, 'stock.adjust')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  perform 1 from public.firms where id = p_firm_id for update;
  insert into public.stock_transfers (firm_id, number, from_project_id, from_store_id, to_project_id, to_store_id, notes, created_by)
  values (p_firm_id, coalesce((select max(number) from public.stock_transfers where firm_id = p_firm_id), 0) + 1,
          f.project_id, f.store_id, t.project_id, t.store_id, nullif(trim(coalesce(p_notes, '')), ''), auth.uid())
  returning id into v_id;
  for l in select * from jsonb_array_elements(p_lines) loop
    begin
      v_item := public.try_uuid(l ->> 'item_id');
      v_qty := (l ->> 'qty')::numeric;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_qty is null or v_qty <= 0
       or not exists (select 1 from public.catalog_items where id = v_item and firm_id = p_firm_id and active) then
      raise exception 'invalid_input';
    end if;
    insert into public.stock_transfer_lines (firm_id, transfer_id, item_id, qty) values (p_firm_id, v_id, v_item, v_qty);
  end loop;
  return v_id;
end;
$$;

-- requested → picked_up. Checks stock at the from-location for every item, then takes it out.
create or replace function public.pickup_transfer(p_transfer_id uuid, p_rider_id uuid default null)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.stock_transfers;
begin
  select * into t from public.stock_transfers where id = p_transfer_id for update;
  if t.id is null or not public.can_view_transfer(t.id) then
    raise exception 'not_authorized';
  end if;
  if t.status <> 'requested' then
    raise exception 'invalid_state';
  end if;
  if not (public.has_permission(t.firm_id, 'stock.adjust') or t.rider_id = auth.uid() or t.created_by = auth.uid()) then
    raise exception 'not_authorized';
  end if;
  if p_rider_id is not null and not exists (select 1 from public.firm_memberships
                                            where firm_id = t.firm_id and user_id = p_rider_id and status = 'active') then
    raise exception 'invalid_input';
  end if;
  perform public.assert_firm_writable(t.firm_id, false);
  perform 1 from public.firms where id = t.firm_id for update;
  if exists (select 1 from public.stock_transfer_lines l where l.transfer_id = t.id
             group by l.item_id having public.stock_qty(l.item_id, t.from_project_id, t.from_store_id) < sum(l.qty)) then
    raise exception 'insufficient_stock';
  end if;
  insert into public.stock_movements (firm_id, item_id, project_id, store_id, qty, kind, transfer_id, created_by)
  select t.firm_id, l.item_id, t.from_project_id, t.from_store_id, -sum(l.qty), 'transfer_out', t.id, auth.uid()
  from public.stock_transfer_lines l where l.transfer_id = t.id group by l.item_id;
  update public.stock_transfers set status = 'picked_up', picked_up_at = now(), rider_id = coalesce(p_rider_id, rider_id)
  where id = t.id;
end;
$$;

-- picked_up → received, for anyone who can see the destination.
create or replace function public.receive_transfer(p_transfer_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.stock_transfers;
begin
  select * into t from public.stock_transfers where id = p_transfer_id for update;
  if t.id is null or not public.can_view_location(t.to_project_id, t.to_store_id) then
    raise exception 'not_authorized';
  end if;
  if t.status <> 'picked_up' then
    raise exception 'invalid_state';
  end if;
  perform public.assert_firm_writable(t.firm_id, public.caller_is_free_role(t.firm_id));
  insert into public.stock_movements (firm_id, item_id, project_id, store_id, qty, kind, transfer_id, created_by)
  select t.firm_id, l.item_id, t.to_project_id, t.to_store_id, sum(l.qty), 'transfer_in', t.id, auth.uid()
  from public.stock_transfer_lines l where l.transfer_id = t.id group by l.item_id;
  update public.stock_transfers set status = 'received', received_at = now() where id = t.id;
end;
$$;

create or replace function public.cancel_transfer(p_transfer_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.stock_transfers;
begin
  select * into t from public.stock_transfers where id = p_transfer_id for update;
  if t.id is null or not public.can_view_transfer(t.id) then
    raise exception 'not_authorized';
  end if;
  if t.status <> 'requested' then
    raise exception 'invalid_state';
  end if;
  if not (public.has_permission(t.firm_id, 'stock.adjust') or t.created_by = auth.uid()) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(t.firm_id, false);
  update public.stock_transfers set status = 'cancelled' where id = t.id;
end;
$$;

-- A null p_min_qty removes the threshold.
create or replace function public.set_stock_threshold(p_location jsonb, p_item_id uuid, p_min_qty numeric)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v record;
begin
  select * into v from public.visible_location(p_location);
  if not public.has_permission(v.firm_id, 'stock.adjust') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v.firm_id, false);
  if p_min_qty < 0 or not exists (select 1 from public.catalog_items where id = p_item_id and firm_id = v.firm_id) then
    raise exception 'invalid_input';
  end if;
  if p_min_qty is null then
    delete from public.stock_thresholds
    where item_id = p_item_id and project_id is not distinct from v.project_id and store_id is not distinct from v.store_id;
  else
    insert into public.stock_thresholds (firm_id, item_id, project_id, store_id, min_qty)
    values (v.firm_id, p_item_id, v.project_id, v.store_id, p_min_qty)
    on conflict (item_id, project_id, store_id) do update set min_qty = excluded.min_qty;
  end if;
end;
$$;

create or replace function public.set_stock_watch(p_item_id uuid, p_watch boolean)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := (select firm_id from public.catalog_items where id = p_item_id);
begin
  if v_firm is null or not public.is_firm_member(v_firm) then
    raise exception 'not_authorized';
  end if;
  if coalesce(p_watch, false) then
    insert into public.stock_watch (user_id, firm_id, item_id) values (auth.uid(), v_firm, p_item_id) on conflict do nothing;
  else
    delete from public.stock_watch where user_id = auth.uid() and item_id = p_item_id;
  end if;
end;
$$;

-- Item stock per location the caller can see, for every item × location with movements or a threshold.
create or replace function public.firm_stock(p_firm_id uuid)
returns table (item_id uuid, name text, unit text, location_name text, project_id uuid, store_id uuid,
               qty numeric, min_qty numeric, low boolean)
language sql stable security definer set search_path = ''
as $$
  with locs as (
    select distinct m.item_id, m.project_id, m.store_id from public.stock_movements m where m.firm_id = p_firm_id
    union
    select t.item_id, t.project_id, t.store_id from public.stock_thresholds t where t.firm_id = p_firm_id)
  select i.id, i.name, i.unit, public.location_name(x.project_id, x.store_id), x.project_id, x.store_id, q.qty, t.min_qty,
         (t.min_qty is not null and q.qty < t.min_qty)
  from locs x
  join public.catalog_items i on i.id = x.item_id
  cross join lateral (select public.stock_qty(x.item_id, x.project_id, x.store_id) as qty) q
  left join public.stock_thresholds t on t.item_id = x.item_id
    and t.project_id is not distinct from x.project_id and t.store_id is not distinct from x.store_id
  where public.can_view_location(x.project_id, x.store_id) and (q.qty <> 0 or t.min_qty is not null);
$$;

create or replace function public.my_stock_watch(p_firm_id uuid)
returns table (item_id uuid, name text, unit text, location_name text, project_id uuid, store_id uuid, qty numeric, low boolean)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select s.item_id, s.name, s.unit, s.location_name, s.project_id, s.store_id, s.qty, s.low
  from public.firm_stock(p_firm_id) s
  where exists (select 1 from public.stock_watch w where w.user_id = auth.uid() and w.item_id = s.item_id)
  order by s.low desc, s.name, s.location_name;
end;
$$;

create or replace function public.low_stock(p_firm_id uuid)
returns table (item_id uuid, name text, unit text, location_name text, project_id uuid, store_id uuid, qty numeric, min_qty numeric)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select s.item_id, s.name, s.unit, s.location_name, s.project_id, s.store_id, s.qty, s.min_qty
  from public.firm_stock(p_firm_id) s where s.low
  order by s.name, s.location_name;
end;
$$;

create or replace function public.most_ordered_items(p_firm_id uuid, p_days int default 90)
returns table (item_id uuid, name text, unit text, order_count int)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select i.id, i.name, i.unit, count(distinct r.id)::int
  from public.material_request_lines l
  join public.material_requests r on r.id = l.request_id
  join public.catalog_items i on i.id = l.item_id
  where r.firm_id = p_firm_id and i.active and r.status not in ('cancelled', 'rejected')
    and r.created_at > now() - make_interval(days => greatest(coalesce(p_days, 90), 1))
  group by i.id, i.name, i.unit
  order by count(distinct r.id) desc, i.name
  limit 10;
end;
$$;

create or replace function public.list_transfers(p_firm_id uuid)
returns table (id uuid, number int, status public.transfer_status, from_name text, to_name text,
               from_project_id uuid, from_store_id uuid, to_project_id uuid, to_store_id uuid,
               rider_id uuid, created_by uuid, line_count int, created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm_id) then
    raise exception 'not_authorized';
  end if;
  return query
  select t.id, t.number, t.status, public.location_name(t.from_project_id, t.from_store_id),
         public.location_name(t.to_project_id, t.to_store_id), t.from_project_id, t.from_store_id,
         t.to_project_id, t.to_store_id, t.rider_id, t.created_by,
         (select count(*)::int from public.stock_transfer_lines l where l.transfer_id = t.id), t.created_at
  from public.stock_transfers t
  where t.firm_id = p_firm_id and public.can_view_transfer(t.id)
  order by t.created_at desc, t.number desc;
end;
$$;

grant execute on function public.stock_levels(jsonb) to authenticated;
grant execute on function public.item_timeline(uuid, jsonb) to authenticated;
grant execute on function public.adjust_stock(jsonb, uuid, public.stock_move_kind, numeric, text) to authenticated;
grant execute on function public.create_transfer(uuid, jsonb, jsonb, jsonb, text) to authenticated;
grant execute on function public.pickup_transfer(uuid, uuid) to authenticated;
grant execute on function public.receive_transfer(uuid) to authenticated;
grant execute on function public.cancel_transfer(uuid) to authenticated;
grant execute on function public.set_stock_threshold(jsonb, uuid, numeric) to authenticated;
grant execute on function public.set_stock_watch(uuid, boolean) to authenticated;
grant execute on function public.my_stock_watch(uuid) to authenticated;
grant execute on function public.low_stock(uuid) to authenticated;
grant execute on function public.most_ordered_items(uuid, int) to authenticated;
grant execute on function public.list_transfers(uuid) to authenticated;
