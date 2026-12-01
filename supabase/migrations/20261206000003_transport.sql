-- Stage 6: transport, machine and tool requests. Raised from site (materials.request), approved like material
-- requests (approvals.approve), assigned to a vendor and rider (materials.buy), photographed at pickup and drop.

create or replace function public.next_doc_number(p_firm uuid, p_table text)
returns int language plpgsql security definer set search_path = ''
as $$
begin
  perform 1 from public.firms where id = p_firm for no key update;
  if p_table = 'purchase_orders' then
    return coalesce((select max(number) from public.purchase_orders where firm_id = p_firm), 0) + 1;
  elsif p_table = 'transport_requests' then
    return coalesce((select max(number) from public.transport_requests where firm_id = p_firm), 0) + 1;
  elsif p_table = 'goods_receipts' then
    return coalesce((select max(number) from public.goods_receipts where firm_id = p_firm), 0) + 1;
  end if;
  raise exception 'invalid_input';
end;
$$;

create or replace function public.record_purchase_bill(p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_vendor public.vendors;
  v_po public.purchase_orders;
  v_project uuid;
  v_head uuid := public.try_uuid(v ->> 'cost_head_id');
  v_no text := trim(coalesce(v ->> 'bill_no', ''));
  v_date date;
  v_type public.bill_type;
  v_photos text[];
  v_path text;
  l jsonb;
  v_pos int := 0;
  v_qty numeric;
  v_rate bigint;
  v_gst numeric;
  v_po_line public.purchase_order_lines;
  v_taxable bigint;
  v_tax bigint;
  v_mismatch boolean := false;
begin
  select * into v_vendor from public.vendors where id = public.try_uuid(v ->> 'vendor_id');
  if v_vendor.id is null or v_id is null then
    raise exception 'invalid_input';
  end if;
  if not (public.has_permission(v_vendor.firm_id, 'accounts.manage') or public.has_permission(v_vendor.firm_id, 'materials.buy')) then
    raise exception 'not_authorized';
  end if;
  if exists (select 1 from public.purchase_bills where id = v_id) then
    if not exists (select 1 from public.purchase_bills where id = v_id and firm_id = v_vendor.firm_id) then
      raise exception 'invalid_input';
    end if;
    return v_id;
  end if;
  perform public.assert_firm_writable(v_vendor.firm_id, false);
  begin
    v_date := (v ->> 'bill_date')::date;
    v_type := (v ->> 'bill_type')::public.bill_type;
    v_photos := coalesce(array(select jsonb_array_elements_text(coalesce(v -> 'photo_paths', '[]'::jsonb))), '{}');
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_date is null or v_type is null or v_type = 'none' or char_length(v_no) not between 1 and 40
     or not exists (select 1 from public.cost_heads where id = v_head and firm_id = v_vendor.firm_id)
     or jsonb_typeof(v -> 'lines') <> 'array' or jsonb_array_length(v -> 'lines') = 0 then
    raise exception 'invalid_input';
  end if;
  if v_date > public.ist_date(now()) then
    raise exception 'invalid_time';
  end if;
  if public.try_uuid(v ->> 'po_id') is not null then
    select * into v_po from public.purchase_orders where id = public.try_uuid(v ->> 'po_id');
    if v_po.id is null or v_po.vendor_id <> v_vendor.id or v_po.status = 'cancelled' then
      raise exception 'invalid_input';
    end if;
    v_project := v_po.project_id;
  else
    v_project := public.try_uuid(v ->> 'project_id');
    if v_project is not null and public.project_firm(v_project) is distinct from v_vendor.firm_id then
      raise exception 'invalid_input';
    end if;
  end if;
  foreach v_path in array v_photos loop
    if v_path not like v_vendor.firm_id::text || '/bills/' || v_id::text || '/%'
       or not exists (select 1 from storage.objects where bucket_id = 'project-files' and name = v_path) then
      raise exception 'invalid_input';
    end if;
  end loop;
  if exists (select 1 from public.purchase_bills where vendor_id = v_vendor.id and lower(bill_no) = lower(v_no) and not cancelled) then
    raise exception 'duplicate_bill';
  end if;
  if public.vendor_period_locked(v_vendor.id, v_date) then
    raise exception 'period_settled';
  end if;

  if public.try_uuid(v ->> 'transport_request_id') is not null and not exists (
       select 1 from public.transport_requests t where t.id = public.try_uuid(v ->> 'transport_request_id')
         and t.firm_id = v_vendor.firm_id and t.vendor_id = v_vendor.id and t.status in ('in_progress', 'completed')) then
    raise exception 'invalid_input';
  end if;
  insert into public.purchase_bills (id, firm_id, vendor_id, po_id, project_id, cost_head_id, bill_no, bill_date, due_date, bill_type,
                                     vendor_gstin, photo_paths, created_by, transport_request_id)
  values (v_id, v_vendor.firm_id, v_vendor.id, v_po.id, v_project, v_head, v_no, v_date, v_date + v_vendor.credit_days, v_type,
          v_vendor.gstin, v_photos, auth.uid(), public.try_uuid(v ->> 'transport_request_id'));

  for l in select value from jsonb_array_elements(v -> 'lines') loop
    v_pos := v_pos + 1;
    begin
      v_qty := (l ->> 'qty')::numeric;
      v_rate := (l ->> 'rate_paise')::bigint;
      v_gst := coalesce((l ->> 'gst_rate')::numeric, 0);
    exception when others then
      raise exception 'invalid_input';
    end;
    if v_qty is null or v_qty <= 0 or v_rate is null or v_rate < 0 or not public.gst_rate_ok(v_gst)
       or char_length(trim(coalesce(l ->> 'description', ''))) not between 1 and 300 then
      raise exception 'invalid_input';
    end if;
    v_po_line := null;
    if public.try_uuid(l ->> 'po_line_id') is not null then
      select * into v_po_line from public.purchase_order_lines where id = public.try_uuid(l ->> 'po_line_id');
      if v_po_line.id is null or v_po_line.po_id is distinct from v_po.id then
        raise exception 'invalid_input';
      end if;
      if v_po_line.rate_paise <> v_rate then
        v_mismatch := true;
      end if;
    end if;
    if v_type = 'non_gst' then
      v_gst := 0;
    end if;
    v_taxable := round(v_qty * v_rate);
    v_tax := round(v_taxable * v_gst / 100);
    insert into public.purchase_bill_lines (firm_id, bill_id, position, po_line_id, description, qty, rate_paise, gst_rate,
                                            taxable_paise, gst_paise)
    values (v_vendor.firm_id, v_id, v_pos, v_po_line.id, trim(l ->> 'description'), v_qty, v_rate, v_gst, v_taxable, v_tax);
  end loop;

  update public.purchase_bills b
  set taxable_paise = s.taxable, gst_paise = s.tax, total_paise = s.taxable + s.tax, rate_mismatch = v_mismatch
  from (select sum(taxable_paise)::bigint taxable, sum(gst_paise)::bigint tax from public.purchase_bill_lines where bill_id = v_id) s
  where b.id = v_id;
  update public.purchase_bills
  set over_budget = project_id is not null and public.head_over_budget(project_id, cost_head_id, 0)
  where id = v_id;
  return v_id;
end;
$$;

-- The assigned rider and the raiser always see their own request, besides project viewers.
create or replace function public.can_view_transport(p_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((select public.is_firm_member(firm_id)
                          and (public.can_view_project(project_id) or rider_id = auth.uid() or requested_by = auth.uid())
                   from public.transport_requests where id = p_id), false)
$$;

-- Validates request input; returns the row to store. Internal.
create or replace function public.transport_from_input(p_project uuid, p jsonb)
returns public.transport_requests language plpgsql stable security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  t public.transport_requests;
begin
  t.project_id := p_project;
  t.firm_id := public.project_firm(p_project);
  begin
    t.kind := (v ->> 'kind')::public.transport_kind;
    t.title := trim(coalesce(v ->> 'title', ''));
    t.details := nullif(trim(coalesce(v ->> 'details', '')), '');
    t.from_location := nullif(trim(coalesce(v ->> 'from_location', '')), '');
    t.to_location := nullif(trim(coalesce(v ->> 'to_location', '')), '');
    t.qty := (v ->> 'qty')::numeric;
    t.needed_on := (v ->> 'needed_on')::date;
    t.days := (v ->> 'days')::numeric;
    t.activity_id := public.try_uuid(v ->> 'activity_id');
  exception when others then
    raise exception 'invalid_input';
  end;
  if t.kind is null or char_length(t.title) not between 1 and 200 or t.needed_on is null
     or (t.qty is not null and t.qty <= 0) or (t.days is not null and t.days <= 0)
     or (t.activity_id is not null and not exists (select 1 from public.activities where id = t.activity_id and project_id = p_project)) then
    raise exception 'invalid_input';
  end if;
  if t.needed_on < public.ist_date(now()) then
    raise exception 'invalid_dates';
  end if;
  return t;
end;
$$;

-- Locks a request and checks the caller's right for p_action and the allowed states. Internal.
create or replace function public.lock_transport_for(p_id uuid, p_states public.transport_status[], p_action text)
returns public.transport_requests language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests;
  v_ok boolean;
begin
  select * into t from public.transport_requests where id = p_id for update;
  if t.id is null or not public.can_view_transport(t.id) then
    raise exception 'not_authorized';
  end if;
  v_ok := case p_action
    when 'raiser' then t.requested_by = auth.uid()
    when 'approve' then public.has_permission(t.firm_id, 'approvals.approve')
    when 'buy' then public.has_permission(t.firm_id, 'materials.buy')
    when 'rider' then t.rider_id = auth.uid() or public.has_permission(t.firm_id, 'materials.buy')
    when 'cancel' then case when t.status in ('draft', 'pending_approval')
                         then t.requested_by = auth.uid() or public.has_permission(t.firm_id, 'approvals.approve')
                              or public.has_permission(t.firm_id, 'materials.buy')
                         else public.has_permission(t.firm_id, 'approvals.approve') or public.has_permission(t.firm_id, 'materials.buy') end
    else false end;
  if not coalesce(v_ok, false) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(t.firm_id, false);
  if not t.status = any (p_states) then
    raise exception 'invalid_state';
  end if;
  return t;
end;
$$;

-- Photos must exist under {firm}/transport/{id}/; at least one. Internal.
create or replace function public.assert_transport_photos(t public.transport_requests, p_photos text[])
returns void language plpgsql stable security definer set search_path = ''
as $$
declare
  v_path text;
begin
  if coalesce(cardinality(p_photos), 0) = 0 then
    raise exception 'invalid_input';
  end if;
  foreach v_path in array p_photos loop
    if v_path not like t.firm_id::text || '/transport/' || t.id::text || '/%'
       or not exists (select 1 from storage.objects where bucket_id = 'project-files' and name = v_path) then
      raise exception 'invalid_input';
    end if;
  end loop;
end;
$$;

create or replace function public.create_transport_request(p_project uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests;
  v_id uuid;
begin
  if public.project_firm(p_project) is null or not public.can_view_project(p_project)
     or not public.has_permission(public.project_firm(p_project), 'materials.request') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(public.project_firm(p_project), false);
  t := public.transport_from_input(p_project, p);
  insert into public.transport_requests (firm_id, number, project_id, activity_id, kind, title, details, from_location, to_location,
                                         qty, needed_on, days, requested_by)
  values (t.firm_id, public.next_doc_number(t.firm_id, 'transport_requests'), p_project, t.activity_id, t.kind, t.title, t.details,
          t.from_location, t.to_location, t.qty, t.needed_on, t.days, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.update_transport_request(p_id uuid, p jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests := public.lock_transport_for(p_id, '{draft}', 'raiser');
  n public.transport_requests;
begin
  n := public.transport_from_input(t.project_id, p);
  update public.transport_requests set activity_id = n.activity_id, kind = n.kind, title = n.title, details = n.details,
    from_location = n.from_location, to_location = n.to_location, qty = n.qty, needed_on = n.needed_on, days = n.days,
    updated_at = now()
  where id = t.id;
end;
$$;

create or replace function public.submit_transport_request(p_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests := public.lock_transport_for(p_id, '{draft}', 'raiser');
begin
  update public.transport_requests set status = 'pending_approval', submitted_at = now(), updated_at = now() where id = t.id;
end;
$$;

create or replace function public.decide_transport_request(p_id uuid, p_approve boolean, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests := public.lock_transport_for(p_id, '{pending_approval}', 'approve');
begin
  if p_approve is null or (not p_approve and char_length(trim(coalesce(p_reason, ''))) = 0) then
    raise exception 'invalid_input';
  end if;
  update public.transport_requests
  set status = case when p_approve then 'approved'::public.transport_status else 'rejected' end,
      reject_reason = case when p_approve then null else trim(p_reason) end,
      approved_by = case when p_approve then auth.uid() end, approved_at = case when p_approve then now() end, updated_at = now()
  where id = t.id;
end;
$$;

create or replace function public.assign_transport(p_id uuid, p_vendor uuid, p_rider uuid, p_amount bigint)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests := public.lock_transport_for(p_id, '{approved,assigned}', 'buy');
begin
  if p_vendor is null or not exists (select 1 from public.vendors where id = p_vendor and firm_id = t.firm_id)
     or (p_rider is not null and not exists (select 1 from public.firm_memberships where firm_id = t.firm_id and user_id = p_rider and status = 'active'))
     or (p_amount is not null and p_amount < 0) then
    raise exception 'invalid_input';
  end if;
  update public.transport_requests set status = 'assigned', vendor_id = p_vendor, rider_id = p_rider, amount_paise = p_amount, updated_at = now()
  where id = t.id;
end;
$$;

create or replace function public.start_transport(p_id uuid, p_photos text[])
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests := public.lock_transport_for(p_id, '{assigned}', 'rider');
begin
  perform public.assert_transport_photos(t, p_photos);
  update public.transport_requests set status = 'in_progress', pickup_photos = p_photos, picked_up_at = now(), updated_at = now()
  where id = t.id;
end;
$$;

create or replace function public.complete_transport(p_id uuid, p_photos text[])
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests := public.lock_transport_for(p_id, '{in_progress}', 'rider');
begin
  perform public.assert_transport_photos(t, p_photos);
  update public.transport_requests set status = 'completed', drop_photos = p_photos, completed_at = now(), updated_at = now()
  where id = t.id;
end;
$$;

create or replace function public.cancel_transport(p_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  t public.transport_requests := public.lock_transport_for(p_id, '{draft,pending_approval,approved,assigned}', 'cancel');
begin
  update public.transport_requests set status = 'cancelled', updated_at = now() where id = t.id;
end;
$$;

-- Filters: mine, to_approve, open (pending_approval … in_progress), all. Newest first.
create or replace function public.list_transport_requests(p_firm uuid, p_filter text)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(t) || jsonb_build_object(
    'project_name', p.name,
    'activity_name', (select a.name from public.activities a where a.id = t.activity_id),
    'vendor_name', (select v.name from public.vendors v where v.id = t.vendor_id),
    'rider_name', (select pr.full_name from public.profiles pr where pr.id = t.rider_id),
    'requested_by_name', (select pr.full_name from public.profiles pr where pr.id = t.requested_by),
    'mine', t.requested_by = auth.uid())
  from public.transport_requests t join public.projects p on p.id = t.project_id
  where t.firm_id = p_firm and public.can_view_transport(t.id)
    and case coalesce(p_filter, 'all')
          when 'mine' then t.requested_by = auth.uid() or t.rider_id = auth.uid()
          when 'to_approve' then t.status = 'pending_approval' and public.has_permission(p_firm, 'approvals.approve')
          when 'open' then t.status in ('pending_approval', 'approved', 'assigned', 'in_progress')
          else true end
  order by t.created_at desc;
end;
$$;

grant execute on function public.create_transport_request(uuid, jsonb) to authenticated;
grant execute on function public.update_transport_request(uuid, jsonb) to authenticated;
grant execute on function public.submit_transport_request(uuid) to authenticated;
grant execute on function public.decide_transport_request(uuid, boolean, text) to authenticated;
grant execute on function public.assign_transport(uuid, uuid, uuid, bigint) to authenticated;
grant execute on function public.start_transport(uuid, text[]) to authenticated;
grant execute on function public.complete_transport(uuid, text[]) to authenticated;
grant execute on function public.cancel_transport(uuid) to authenticated;
grant execute on function public.list_transport_requests(uuid, text) to authenticated;
