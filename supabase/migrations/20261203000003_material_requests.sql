-- Material request lifecycle. One RPC per transition; each locks the request, checks the current status
-- (invalid_state when the request has moved on), checks the caller's right, then writes.

-- Parses {"project_id": …} or {"store_id": …}. Returns (project_id, store_id, firm_id); firm is null when invalid.
create or replace function public.parse_location(p_location jsonb, out project_id uuid, out store_id uuid, out firm_id uuid)
language plpgsql stable security definer set search_path = ''
as $$
begin
  project_id := public.try_uuid(p_location ->> 'project_id');
  store_id := public.try_uuid(p_location ->> 'store_id');
  firm_id := public.location_firm(project_id, store_id);
end;
$$;

-- Next per-firm request number. Locks the firm row so concurrent requests cannot share a number.
create or replace function public.next_request_number(p_firm_id uuid)
returns int language plpgsql security definer set search_path = ''
as $$
begin
  perform 1 from public.firms where id = p_firm_id for update;
  return coalesce((select max(number) from public.material_requests where firm_id = p_firm_id), 0) + 1;
end;
$$;

-- What the caller may do on a request, ignoring its status. Internal.
create or replace function public.request_role_can(p_req public.material_requests, p_action text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null or not public.is_firm_member(p_req.firm_id) or not public.can_view_request(p_req.id) then
    return false;
  end if;
  return case p_action
    when 'edit_draft' then p_req.requested_by = v_me
      or (public.has_permission(p_req.firm_id, 'materials.request') and public.can_view_location(p_req.project_id, p_req.store_id))
    when 'edit_pending' then public.has_permission(p_req.firm_id, 'approvals.approve')
    when 'submit' then p_req.requested_by = v_me
    when 'approve' then public.has_permission(p_req.firm_id, 'approvals.approve')
    when 'buy' then public.has_permission(p_req.firm_id, 'materials.buy')
    when 'rider' then p_req.rider_id = v_me or public.has_permission(p_req.firm_id, 'materials.buy')
    when 'verify' then p_req.requested_by = v_me or public.has_permission(p_req.firm_id, 'approvals.approve')
      or (p_req.project_id is not null and public.has_role(p_req.firm_id, '{project_manager}')
          and public.can_manage_project(p_req.project_id))
    when 'cancel_early' then p_req.requested_by = v_me or public.has_permission(p_req.firm_id, 'approvals.approve')
    when 'cancel_late' then public.has_permission(p_req.firm_id, 'materials.buy')
    else false
  end;
end;
$$;

-- Locks the request, checks state then right, and checks the firm can be written to. Internal.
create or replace function public.lock_request_for(p_request_id uuid, p_states public.material_request_status[], p_action text)
returns public.material_requests language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests;
begin
  select * into r from public.material_requests where id = p_request_id for update;
  if r.id is null or not public.can_view_request(r.id) then
    raise exception 'not_authorized';
  end if;
  if not (r.status = any (p_states)) then
    raise exception 'invalid_state';
  end if;
  if not public.request_role_can(r, p_action) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(r.firm_id, public.caller_is_free_role(r.firm_id));
  return r;
end;
$$;

-- Replaces a request's lines. p_lines: [{item_id, qty, rate_paise, issued_to?, ffe_item_id?}]. Internal.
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
end;
$$;

create or replace function public.create_material_request(p_firm_id uuid, p_location jsonb, p_kind public.request_kind,
                                                          p_urgency public.request_urgency, p_lines jsonb, p_remarks text,
                                                          p_activity_id uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_loc record;
  r public.material_requests;
begin
  select * into v_loc from public.parse_location(p_location);
  if v_loc.firm_id is null or v_loc.firm_id <> p_firm_id or p_kind is null
     or (p_activity_id is not null and not exists (select 1 from public.activities
                                                   where id = p_activity_id and project_id = v_loc.project_id)) then
    raise exception 'invalid_input';
  end if;
  if not public.can_view_location(v_loc.project_id, v_loc.store_id)
     or not (public.has_permission(p_firm_id, 'materials.request')
             or (p_kind = 'photo' and public.has_permission(p_firm_id, 'materials.photo_request'))) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, public.caller_is_free_role(p_firm_id));

  insert into public.material_requests (firm_id, number, project_id, store_id, kind, urgency, activity_id, remarks, requested_by)
  values (p_firm_id, public.next_request_number(p_firm_id), v_loc.project_id, v_loc.store_id, p_kind,
          coalesce(p_urgency, 'normal'), p_activity_id, nullif(trim(coalesce(p_remarks, '')), ''), auth.uid())
  returning * into r;
  perform public.replace_request_lines(r, p_lines);
  return r.id;
end;
$$;

create or replace function public.update_request_draft(p_request_id uuid, p_urgency public.request_urgency, p_lines jsonb,
                                                       p_remarks text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests;
  v_status public.material_request_status;
begin
  select status into v_status from public.material_requests where id = p_request_id;
  r := public.lock_request_for(p_request_id, '{draft,pending_approval}',
                               case when v_status = 'pending_approval' then 'edit_pending' else 'edit_draft' end);
  perform public.replace_request_lines(r, p_lines);
  update public.material_requests
  set urgency = coalesce(p_urgency, urgency), remarks = nullif(trim(coalesce(p_remarks, '')), ''), updated_at = now()
  where id = r.id;
end;
$$;

create or replace function public.submit_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{draft}', 'submit');
begin
  if r.kind = 'standard' and not exists (select 1 from public.material_request_lines where request_id = r.id) then
    raise exception 'invalid_input';
  end if;
  update public.material_requests set status = 'pending_approval', submitted_at = now(), updated_at = now() where id = r.id;
end;
$$;

-- p_rate_marks: {line_id: 'approved' | 'wrong'}; unmarked lines become 'approved'.
create or replace function public.approve_request(p_request_id uuid, p_rate_marks jsonb default '{}')
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{pending_approval}', 'approve');
  v_marks jsonb := coalesce(p_rate_marks, '{}');
begin
  if not exists (select 1 from public.material_request_lines where request_id = r.id)
     or jsonb_typeof(v_marks) <> 'object'
     or exists (select 1 from jsonb_each_text(v_marks) m
                where m.value not in ('approved', 'wrong')
                   or not exists (select 1 from public.material_request_lines
                                  where request_id = r.id and id = public.try_uuid(m.key))) then
    raise exception 'invalid_input';
  end if;
  update public.material_request_lines
  set rate_status = coalesce(v_marks ->> id::text, 'approved')::public.line_rate_status
  where request_id = r.id;
  update public.material_requests set status = 'approved', approved_by = auth.uid(), approved_at = now(), updated_at = now()
  where id = r.id;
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
end;
$$;

-- p_line_vendors: {line_id: vendor_id}.
create or replace function public.assign_purchase(p_request_id uuid, p_rider_id uuid, p_line_vendors jsonb default '{}')
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{approved}', 'buy');
  v_map jsonb := coalesce(p_line_vendors, '{}');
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
end;
$$;

create or replace function public.mark_picked_up(p_request_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{waiting_delivery}', 'rider');
begin
  update public.material_requests set status = 'picked_up', picked_up_at = now(), updated_at = now() where id = r.id;
end;
$$;

-- p_lines: {line_id: {delivered_qty, unavailable}} for every line. Adds stock, makes one balance draft for what
-- did not arrive, and marks fully delivered FF&E items delivered. Returns the balance request id or null.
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

  update public.material_requests set status = 'delivered_bill_pending', delivered_at = now(), updated_at = now() where id = r.id;
  return v_balance;
end;
$$;

create or replace function public.record_bill(p_request_id uuid, p_bill_type public.bill_type, p_payment_mode public.payment_mode)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{delivered_bill_pending}', 'rider');
begin
  if p_bill_type is null or p_payment_mode is null then
    raise exception 'invalid_input';
  end if;
  update public.material_requests
  set status = 'delivered_bill_uploaded', bill_type = p_bill_type, payment_mode = p_payment_mode, updated_at = now()
  where id = r.id;
end;
$$;

create or replace function public.verify_request(p_request_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests := public.lock_request_for(p_request_id, '{delivered_bill_pending,delivered_bill_uploaded}', 'verify');
begin
  update public.material_requests set status = 'verified', verified_by = auth.uid(), verified_at = now(), updated_at = now()
  where id = r.id;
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
end;
$$;

create or replace function public.register_request_file(p_request_id uuid, p_path text, p_name text, p_mime text,
                                                        p_size_bytes bigint, p_kind public.request_file_kind)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  r public.material_requests;
  v_prefix text;
  v_id uuid;
begin
  select * into r from public.material_requests where id = p_request_id;
  if r.id is null or not public.can_view_request(r.id) then
    raise exception 'not_authorized';
  end if;
  if public.caller_is_free_role(r.firm_id) and r.requested_by is distinct from auth.uid() then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(r.firm_id, public.caller_is_free_role(r.firm_id));
  v_prefix := r.firm_id::text || '/materials/' || r.id::text || '/';
  if p_path is null or left(p_path, char_length(v_prefix)) <> v_prefix or char_length(p_path) <= char_length(v_prefix)
     or char_length(trim(coalesce(p_name, ''))) = 0 or coalesce(p_size_bytes, -1) < 0 or p_kind is null then
    raise exception 'invalid_input';
  end if;
  insert into public.material_request_files (firm_id, request_id, kind, path, name, mime, size_bytes, uploaded_by)
  values (r.firm_id, r.id, p_kind, p_path, trim(p_name), p_mime, p_size_bytes, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- Recent orders of items: count at this location in the last 14 days, and the last approved rate and vendor
-- anywhere in the firm (shown only with rates.view).
create or replace function public.recent_item_orders(p_location jsonb, p_item_ids uuid[])
returns table (item_id uuid, recent_count int, last_rate_paise bigint, last_vendor text, last_ordered_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_loc record;
  v_rates boolean;
begin
  select * into v_loc from public.parse_location(p_location);
  if v_loc.firm_id is null or not public.can_view_location(v_loc.project_id, v_loc.store_id) then
    raise exception 'not_authorized';
  end if;
  v_rates := public.has_permission(v_loc.firm_id, 'rates.view');
  return query
  select i.id,
    (select count(*)::int from public.material_request_lines l join public.material_requests r on r.id = l.request_id
     where l.item_id = i.id and r.firm_id = v_loc.firm_id
       and r.project_id is not distinct from v_loc.project_id and r.store_id is not distinct from v_loc.store_id
       and r.status not in ('cancelled', 'rejected') and r.created_at > now() - interval '14 days'),
    case when v_rates then last.rate_paise end,
    case when v_rates then last.vendor_name end,
    last.approved_at
  from public.catalog_items i
  left join lateral (
    select l.rate_paise, v.name as vendor_name, r.approved_at
    from public.material_request_lines l
    join public.material_requests r on r.id = l.request_id
    left join public.vendors v on v.id = l.vendor_id
    where l.item_id = i.id and r.firm_id = v_loc.firm_id and r.approved_at is not null
      and r.status not in ('cancelled', 'rejected')
    order by r.approved_at desc, l.position
    limit 1) last on true
  where i.id = any (p_item_ids) and i.firm_id = v_loc.firm_id;
end;
$$;

-- p_filter: mine | to_approve | to_buy | deliveries | all. Only visible rows.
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
    (select coalesce(round(sum(l.qty * l.rate_paise)), 0)::bigint from public.material_request_lines l where l.request_id = r.id),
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

-- Full request with lines, files and what the caller may do now.
create or replace function public.get_material_request(p_request_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  r public.material_requests;
  s text;
begin
  select * into r from public.material_requests where id = p_request_id;
  if r.id is null or not public.can_view_request(r.id) then
    raise exception 'not_authorized';
  end if;
  s := r.status::text;
  return to_jsonb(r) || jsonb_build_object(
    'project_name', (select name from public.projects where id = r.project_id),
    'store_name', (select name from public.stores where id = r.store_id),
    'requested_by_name', (select full_name from public.profiles where id = r.requested_by),
    'rider_name', (select full_name from public.profiles where id = r.rider_id),
    'parent_number', (select number from public.material_requests where id = r.parent_request_id),
    'lines', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', l.id, 'position', l.position, 'item_id', l.item_id, 'item_name', i.name, 'unit', i.unit,
        'brand', i.brand, 'size', i.size, 'qty', l.qty, 'rate_paise', l.rate_paise, 'rate_status', l.rate_status,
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

grant execute on function public.create_material_request(uuid, jsonb, public.request_kind, public.request_urgency, jsonb, text, uuid) to authenticated;
grant execute on function public.update_request_draft(uuid, public.request_urgency, jsonb, text) to authenticated;
grant execute on function public.submit_request(uuid) to authenticated;
grant execute on function public.approve_request(uuid, jsonb) to authenticated;
grant execute on function public.reject_request(uuid, text) to authenticated;
grant execute on function public.assign_purchase(uuid, uuid, jsonb) to authenticated;
grant execute on function public.mark_picked_up(uuid) to authenticated;
grant execute on function public.record_delivery(uuid, jsonb) to authenticated;
grant execute on function public.record_bill(uuid, public.bill_type, public.payment_mode) to authenticated;
grant execute on function public.verify_request(uuid) to authenticated;
grant execute on function public.cancel_request(uuid) to authenticated;
grant execute on function public.register_request_file(uuid, text, text, text, bigint, public.request_file_kind) to authenticated;
grant execute on function public.recent_item_orders(jsonb, uuid[]) to authenticated;
grant execute on function public.list_material_requests(uuid, text) to authenticated;
grant execute on function public.get_material_request(uuid) to authenticated;
