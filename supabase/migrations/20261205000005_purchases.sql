-- Stage 5: purchase orders and goods received notes, made by the Stage 3 request flow.
-- assign_purchase makes one PO per vendor on the request; record_delivery makes one GRN per PO.

-- Next PO or GRN number for a firm (locks the firm row). Internal.
create or replace function public.next_doc_number(p_firm uuid, p_table text)
returns int language plpgsql security definer set search_path = ''
as $$
begin
  perform 1 from public.firms where id = p_firm for update;
  if p_table = 'purchase_orders' then
    return coalesce((select max(number) from public.purchase_orders where firm_id = p_firm), 0) + 1;
  elsif p_table = 'goods_receipts' then
    return coalesce((select max(number) from public.goods_receipts where firm_id = p_firm), 0) + 1;
  end if;
  raise exception 'invalid_input';
end;
$$;

create or replace function public.assign_purchase(p_request_id uuid, p_rider_id uuid, p_line_vendors jsonb default '{}')
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{approved}', 'buy');
  v_map jsonb := coalesce(p_line_vendors, '{}');
  v_vendor uuid;
  v_po uuid;
begin
  if p_rider_id is null
     or not exists (select 1 from public.firm_memberships where firm_id = r.firm_id and user_id = p_rider_id and status = 'active')
     or jsonb_typeof(v_map) <> 'object'
     or exists (select 1 from jsonb_each_text(v_map) m
                where not exists (select 1 from public.material_request_lines where request_id = r.id and id = public.try_uuid(m.key))
                   or not exists (select 1 from public.vendors where firm_id = r.firm_id and id = public.try_uuid(m.value))) then
    raise exception 'invalid_input';
  end if;
  update public.material_request_lines set vendor_id = public.try_uuid(v_map ->> id::text)
  where request_id = r.id and v_map ? id::text;
  update public.material_requests set status = 'waiting_delivery', rider_id = p_rider_id, updated_at = now() where id = r.id;

  -- POs numbered in the order their vendor first appears on the request.
  for v_vendor in select vendor_id from public.material_request_lines
                  where request_id = r.id and vendor_id is not null
                  group by vendor_id order by min(position) loop
    insert into public.purchase_orders (firm_id, number, request_id, vendor_id, project_id, store_id, created_by)
    values (r.firm_id, public.next_doc_number(r.firm_id, 'purchase_orders'), r.id, v_vendor, r.project_id, r.store_id, auth.uid())
    returning id into v_po;
    insert into public.purchase_order_lines (firm_id, po_id, request_line_id, item_id, qty, rate_paise)
    select r.firm_id, v_po, l.id, l.item_id, l.qty, l.rate_paise
    from public.material_request_lines l where l.request_id = r.id and l.vendor_id = v_vendor;
  end loop;
end;
$$;

create or replace function public.record_delivery(p_request_id uuid, p_lines jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{approved,waiting_delivery,picked_up}', 'rider');
  v_map jsonb := coalesce(p_lines, '{}');
  l record;
  v_entry jsonb;
  v_unavail boolean;
  v_qty numeric;
  v_balance uuid;
  v_pos int := 0;
  v_po record;
  v_grn uuid;
begin
  if jsonb_typeof(v_map) <> 'object'
     or exists (select 1 from public.material_request_lines where request_id = r.id and not v_map ? id::text)
     or exists (select 1 from jsonb_object_keys(v_map) k
                where not exists (select 1 from public.material_request_lines where request_id = r.id and id = public.try_uuid(k))) then
    raise exception 'invalid_input';
  end if;

  for l in select * from public.material_request_lines where request_id = r.id order by position loop
    v_entry := v_map -> l.id::text;
    begin
      v_unavail := coalesce((v_entry ->> 'unavailable')::boolean, false);
      v_qty := case when v_unavail then 0 else coalesce((v_entry ->> 'delivered_qty')::numeric, 0) end;
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_qty < 0 then
      raise exception 'invalid_input';
    end if;
    update public.material_request_lines set delivered_qty = v_qty, unavailable = v_unavail where id = l.id;

    if v_qty > 0 then
      insert into public.stock_movements (firm_id, item_id, project_id, store_id, qty, kind, request_id, created_by)
      values (r.firm_id, l.item_id, r.project_id, r.store_id, v_qty, 'delivery', r.id, auth.uid());
    end if;

    if v_qty < l.qty then
      if v_balance is null then
        insert into public.material_requests (firm_id, number, project_id, store_id, kind, urgency, activity_id, remarks,
                                              requested_by, parent_request_id)
        values (r.firm_id, public.next_request_number(r.firm_id), r.project_id, r.store_id, 'standard', r.urgency,
                r.activity_id, 'Balance of MR-' || lpad(r.number::text, 4, '0'), r.requested_by, r.id)
        returning id into v_balance;
      end if;
      v_pos := v_pos + 1;
      insert into public.material_request_lines (firm_id, request_id, position, item_id, qty, rate_paise, issued_to, ffe_item_id)
      values (r.firm_id, v_balance, v_pos, l.item_id, l.qty - v_qty, l.rate_paise, l.issued_to, l.ffe_item_id);
    elsif l.ffe_item_id is not null then
      update public.ffe_items set status = 'delivered', updated_at = now() where id = l.ffe_item_id and status = 'ordered';
    end if;
  end loop;

  -- One GRN per open PO of this request.
  for v_po in select * from public.purchase_orders where request_id = r.id and status = 'open' order by number loop
    insert into public.goods_receipts (firm_id, number, po_id, received_on, created_by)
    values (r.firm_id, public.next_doc_number(r.firm_id, 'goods_receipts'), v_po.id, public.ist_date(now()), auth.uid())
    returning id into v_grn;
    insert into public.goods_receipt_lines (firm_id, grn_id, po_line_id, ordered_qty, received_qty)
    select r.firm_id, v_grn, pl.id, pl.qty, coalesce(ml.delivered_qty, 0)
    from public.purchase_order_lines pl join public.material_request_lines ml on ml.id = pl.request_line_id
    where pl.po_id = v_po.id;
    update public.goods_receipts
    set has_variance = exists (select 1 from public.goods_receipt_lines where grn_id = v_grn and received_qty <> ordered_qty)
    where id = v_grn;
    update public.purchase_orders set status = 'received' where id = v_po.id;
  end loop;

  update public.material_requests set status = 'delivered_bill_pending', delivered_at = now(), updated_at = now() where id = r.id;
  return v_balance;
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
  update public.purchase_orders set status = 'cancelled' where request_id = r.id and status = 'open';
  perform public.release_ffe_items(array(select ffe_item_id from public.material_request_lines
                                         where request_id = r.id and ffe_item_id is not null));
end;
$$;

create or replace function public.can_view_purchases(p_firm uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select public.can_view_accounts(p_firm) or public.has_permission(p_firm, 'materials.buy') $$;

-- Filters: open, received, unbilled (received with no live bill), all. Newest first.
create or replace function public.list_purchase_orders(p_firm uuid, p_filter text)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_purchases(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select jsonb_build_object(
    'id', o.id, 'number', o.number, 'status', o.status, 'vendor_id', o.vendor_id, 'vendor_name', v.name,
    'project_id', o.project_id, 'store_id', o.store_id, 'location_name', public.location_name(o.project_id, o.store_id),
    'request_id', o.request_id, 'request_number', mr.number, 'bill_type', mr.bill_type,
    'total_paise', (select coalesce(round(sum(l.qty * l.rate_paise)), 0)::bigint from public.purchase_order_lines l where l.po_id = o.id),
    'grn_number', g.number, 'received_on', g.received_on, 'has_variance', coalesce(g.has_variance, false),
    'billed', exists (select 1 from public.purchase_bills b where b.po_id = o.id and not b.cancelled),
    'created_at', o.created_at)
  from public.purchase_orders o
  join public.vendors v on v.id = o.vendor_id
  join public.material_requests mr on mr.id = o.request_id
  left join public.goods_receipts g on g.po_id = o.id
  where o.firm_id = p_firm
    and case coalesce(p_filter, 'all')
          when 'open' then o.status = 'open'
          when 'received' then o.status = 'received'
          when 'unbilled' then o.status = 'received'
                               and not exists (select 1 from public.purchase_bills b where b.po_id = o.id and not b.cancelled)
          else true end
  order by o.number desc;
end;
$$;

create or replace function public.get_purchase_order(p_po uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  o public.purchase_orders;
begin
  select * into o from public.purchase_orders where id = p_po;
  if o.id is null or not public.can_view_purchases(o.firm_id) then
    raise exception 'not_authorized';
  end if;
  return jsonb_build_object(
    'id', o.id, 'number', o.number, 'status', o.status, 'vendor_id', o.vendor_id,
    'vendor_name', (select name from public.vendors where id = o.vendor_id),
    'vendor_gstin', (select gstin from public.vendors where id = o.vendor_id),
    'project_id', o.project_id, 'store_id', o.store_id, 'location_name', public.location_name(o.project_id, o.store_id),
    'request_id', o.request_id, 'request_number', (select number from public.material_requests where id = o.request_id),
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'item_id', l.item_id, 'item_name', i.name, 'unit', i.unit, 'qty', l.qty, 'rate_paise', l.rate_paise,
        'received_qty', gl.received_qty, 'variance_qty', gl.variance_qty) order by ml.position)
      from public.purchase_order_lines l
      join public.catalog_items i on i.id = l.item_id
      join public.material_request_lines ml on ml.id = l.request_line_id
      left join public.goods_receipt_lines gl on gl.po_line_id = l.id
      where l.po_id = o.id), '[]'::jsonb),
    'grn', (select jsonb_build_object('id', g.id, 'number', g.number, 'received_on', g.received_on, 'has_variance', g.has_variance)
            from public.goods_receipts g where g.po_id = o.id),
    'bills', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'bill_no', b.bill_no, 'total_paise', b.total_paise,
                                                           'cancelled', b.cancelled) order by b.bill_date)
                       from public.purchase_bills b where b.po_id = o.id), '[]'::jsonb));
end;
$$;

grant execute on function public.can_view_purchases(uuid) to authenticated;
grant execute on function public.list_purchase_orders(uuid, text) to authenticated;
grant execute on function public.get_purchase_order(uuid) to authenticated;
