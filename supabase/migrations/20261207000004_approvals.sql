-- Stage 7A: client design approvals. Options per revision, send → respond; "changes" or "reject" opens the next
-- revision; approval locks the item; a change after approval becomes a variation. Pending approvals can block
-- their linked activities from starting.

-- Rights to author approval items on a project; returns the firm. Internal.
create or replace function public.assert_approval_author(p_project uuid)
returns uuid language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project);
begin
  if v_firm is null or not public.can_view_project(p_project) or not public.has_permission(v_firm, 'design.approvals') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  return v_firm;
end;
$$;

-- Locks an item the author may still edit (draft, changes requested or rejected). Internal.
create or replace function public.lock_editable_item(p_item uuid)
returns public.approval_items language plpgsql security definer set search_path = ''
as $$
declare
  i public.approval_items;
begin
  select * into i from public.approval_items where id = p_item for update;
  if i.id is null then
    raise exception 'not_authorized';
  end if;
  perform public.assert_approval_author(i.project_id);
  if i.status = 'approved' then
    raise exception 'approval_locked';
  elsif i.status = 'pending' then
    raise exception 'invalid_state';
  end if;
  return i;
end;
$$;

-- An item with its options (all revisions, with files), responses, linked activities and the overdue flag. Internal.
create or replace function public.approval_item_json(p_item uuid)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select to_jsonb(i) || jsonb_build_object(
    'overdue', i.status = 'pending' and i.due_date < public.ist_date(now()),
    'activity_ids', coalesce((select jsonb_agg(l.activity_id) from public.approval_activity_links l where l.item_id = i.id), '[]'::jsonb),
    'options', coalesce((select jsonb_agg(to_jsonb(o) || jsonb_build_object('files', coalesce((
                           select jsonb_agg(jsonb_build_object('path', f.path, 'name', f.name, 'mime', f.mime) order by f.created_at)
                           from public.approval_option_files f where f.option_id = o.id), '[]'::jsonb))
                         order by o.revision, o.position)
                         from public.approval_options o where o.item_id = i.id), '[]'::jsonb),
    'responses', coalesce((select jsonb_agg(to_jsonb(r) || jsonb_build_object('by_name', (select full_name from public.profiles where id = r.responded_by))
                           order by r.created_at)
                           from public.approval_responses r where r.item_id = i.id), '[]'::jsonb))
  from public.approval_items i where i.id = p_item
$$;

-- p keys: id?, title, room, category, due_date, blocks_activities, activity_ids[] (the project's; replaces the links).
create or replace function public.upsert_approval_item(p_project uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  v_id uuid := public.try_uuid(v ->> 'id');
  v_firm uuid := public.assert_approval_author(p_project);
  v_title text := trim(coalesce(v ->> 'title', ''));
  v_category public.approval_category;
  v_due date;
  v_blocks boolean;
  v_acts uuid[];
  i public.approval_items;
begin
  if v_id is not null then
    i := public.lock_editable_item(v_id);
    if i.project_id <> p_project then
      raise exception 'invalid_input';
    end if;
  end if;
  begin
    v_category := (v ->> 'category')::public.approval_category;
    v_due := nullif(v ->> 'due_date', '')::date;
    v_blocks := coalesce((v ->> 'blocks_activities')::boolean, false);
    v_acts := array(select (x)::uuid from jsonb_array_elements_text(coalesce(v -> 'activity_ids', '[]'::jsonb)) x);
  exception when others then
    raise exception 'invalid_input';
  end;
  if v_category is null or char_length(v_title) not between 1 and 200
     or exists (select 1 from unnest(v_acts) a where not exists (select 1 from public.activities where id = a and project_id = p_project)) then
    raise exception 'invalid_input';
  end if;
  if v_id is null then
    insert into public.approval_items (firm_id, project_id, title, room, category, due_date, blocks_activities, created_by)
    values (v_firm, p_project, v_title, nullif(trim(coalesce(v ->> 'room', '')), ''), v_category, v_due, v_blocks, auth.uid())
    returning id into v_id;
  else
    update public.approval_items set title = v_title, room = nullif(trim(coalesce(v ->> 'room', '')), ''), category = v_category,
      due_date = v_due, blocks_activities = v_blocks, updated_at = now()
    where id = v_id;
  end if;
  delete from public.approval_activity_links where item_id = v_id;
  insert into public.approval_activity_links (item_id, activity_id, firm_id) select distinct v_id, a, v_firm from unnest(v_acts) a;
  return v_id;
end;
$$;

-- p keys: label, code, brand, price_diff_paise, notes, files [{path, name, mime}] (under the item's folder, stored).
create or replace function public.add_approval_option(p_item uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  i public.approval_items := public.lock_editable_item(p_item);
  v_dir text := i.firm_id || '/projects/' || i.project_id || '/approvals/' || i.id || '/';
  v_label text := trim(coalesce(v ->> 'label', ''));
  v_price bigint;
  v_id uuid;
  v_file jsonb;
begin
  begin
    v_price := nullif(v ->> 'price_diff_paise', '')::bigint;
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(v_label) not between 1 and 120 or jsonb_typeof(coalesce(v -> 'files', '[]'::jsonb)) <> 'array' then
    raise exception 'invalid_input';
  end if;
  for v_file in select * from jsonb_array_elements(coalesce(v -> 'files', '[]'::jsonb)) loop
    if coalesce(v_file ->> 'path', '') not like v_dir || '%' or char_length(coalesce(v_file ->> 'name', '')) = 0
       or not exists (select 1 from storage.objects where bucket_id = 'project-files' and name = v_file ->> 'path') then
      raise exception 'invalid_input';
    end if;
  end loop;
  insert into public.approval_options (firm_id, item_id, revision, label, code, brand, price_diff_paise, notes, position)
  values (i.firm_id, i.id, i.revision, v_label, nullif(trim(coalesce(v ->> 'code', '')), ''), nullif(trim(coalesce(v ->> 'brand', '')), ''),
          v_price, nullif(trim(coalesce(v ->> 'notes', '')), ''),
          coalesce((select max(position) from public.approval_options where item_id = i.id and revision = i.revision), 0) + 1)
  returning id into v_id;
  insert into public.approval_option_files (firm_id, option_id, path, name, mime)
  select i.firm_id, v_id, e ->> 'path', e ->> 'name', nullif(e ->> 'mime', '') from jsonb_array_elements(coalesce(v -> 'files', '[]'::jsonb)) e;
  update public.approval_items set updated_at = now() where id = i.id;
  return v_id;
end;
$$;

create or replace function public.delete_approval_option(p_option uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  o public.approval_options;
  i public.approval_items;
begin
  select * into o from public.approval_options where id = p_option;
  if o.id is null then
    raise exception 'not_authorized';
  end if;
  i := public.lock_editable_item(o.item_id);
  if o.revision <> i.revision then
    raise exception 'invalid_state';
  end if;
  delete from public.approval_options where id = p_option;
end;
$$;

-- Sends the current revision to the client (needs at least one option in it) and notifies the project's portal clients.
create or replace function public.send_approval(p_item uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  i public.approval_items := public.lock_editable_item(p_item);
  v_user uuid;
begin
  if not exists (select 1 from public.approval_options where item_id = i.id and revision = i.revision) then
    raise exception 'invalid_input';
  end if;
  update public.approval_items set status = 'pending', updated_at = now() where id = i.id;
  for v_user in select pm.user_id from public.project_members pm join public.firm_memberships m
                  on m.firm_id = i.firm_id and m.user_id = pm.user_id and m.status = 'active' and 'client' = any (m.roles)
                where pm.project_id = i.project_id loop
    perform public.notify(i.firm_id, v_user, 'approval_pending', 'Approval needed · ' || i.title,
      coalesce(i.room || ' · ', '') || 'R' || i.revision, '/portal/approvals/' || i.id, i.project_id, 'appr:' || i.id || ':r' || i.revision);
  end loop;
end;
$$;

-- The portal client's answer on the current revision. Approve needs one of its options; reject and changes need a comment.
create or replace function public.respond_approval(p_item uuid, p_option uuid, p_response public.approval_response, p_comment text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  i public.approval_items;
  v_comment text := nullif(trim(coalesce(p_comment, '')), '');
begin
  select * into i from public.approval_items where id = p_item for update;
  if i.id is null or not public.is_portal_client(i.project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(i.firm_id, true);
  if i.status = 'approved' then
    raise exception 'approval_locked';
  elsif i.status <> 'pending' then
    raise exception 'invalid_state';
  end if;
  if p_response is null
     or (p_response = 'approved' and not exists (select 1 from public.approval_options where id = p_option and item_id = i.id and revision = i.revision))
     or (p_response <> 'approved' and v_comment is null) then
    raise exception 'invalid_input';
  end if;
  insert into public.approval_responses (firm_id, item_id, revision, option_id, response, comment, responded_by)
  values (i.firm_id, i.id, i.revision, case when p_response = 'approved' then p_option end, p_response, v_comment, auth.uid());
  if p_response = 'approved' then
    update public.approval_items set status = 'approved', approved_option_id = p_option, locked_at = now(), updated_at = now() where id = i.id;
  else
    update public.approval_items set status = case when p_response = 'rejected' then 'rejected' else 'changes_requested' end::public.approval_status,
      revision = revision + 1, updated_at = now()
    where id = i.id;
  end if;
end;
$$;

-- After approval, a change is a draft variation (it may carry a cost); the item reopens at the next revision.
create or replace function public.change_approved_item(p_item uuid, p_reason text, p_amount_paise bigint)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  i public.approval_items;
  v_id uuid;
begin
  select * into i from public.approval_items where id = p_item for update;
  if i.id is null then
    raise exception 'not_authorized';
  end if;
  perform public.assert_approval_author(i.project_id);
  if i.status <> 'approved' then
    raise exception 'invalid_state';
  end if;
  if char_length(trim(coalesce(p_reason, ''))) = 0 or p_amount_paise is null or p_amount_paise < 0 then
    raise exception 'invalid_input';
  end if;
  insert into public.variations (firm_id, project_id, title, description, amount_paise, status, created_by, approval_item_id)
  values (i.firm_id, i.project_id, left('Change: ' || i.title, 200), trim(p_reason), p_amount_paise, 'draft', auth.uid(), i.id)
  returning id into v_id;
  update public.approval_items set status = 'changes_requested', revision = revision + 1, locked_at = null, approved_option_id = null,
    updated_at = now()
  where id = i.id;
  return v_id;
end;
$$;

create or replace function public.list_approval_items(p_project uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.can_view_project(p_project) then
    raise exception 'not_authorized';
  end if;
  return query select public.approval_item_json(i.id) from public.approval_items i where i.project_id = p_project
  order by case i.status when 'pending' then 0 when 'changes_requested' then 1 when 'rejected' then 1 when 'draft' then 2 else 3 end,
           i.due_date nulls last, i.created_at;
end;
$$;

-- One item, for the firm or (once sent) the project's portal client.
create or replace function public.get_approval_item(p_item uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  i public.approval_items;
begin
  select * into i from public.approval_items where id = p_item;
  if i.id is null or not (public.can_view_project(i.project_id) or (public.is_portal_client(i.project_id) and i.status <> 'draft')) then
    raise exception 'not_authorized';
  end if;
  return public.approval_item_json(i.id) || jsonb_build_object('project_name', (select name from public.projects where id = i.project_id));
end;
$$;

-- Activities wait for their blocking approvals before they start or finish.
create or replace function public.activity_status_gate()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.status in ('in_progress', 'done') and old.status is distinct from new.status
     and old.status not in ('in_progress', 'done')
     and exists (select 1 from public.approval_activity_links l join public.approval_items i on i.id = l.item_id
                 where l.activity_id = new.id and i.blocks_activities and i.status <> 'approved') then
    raise exception 'approvals_pending';
  end if;
  return new;
end;
$$;

create trigger activities_status_gate before update of status on public.activities
for each row execute function public.activity_status_gate();

grant execute on function public.upsert_approval_item(uuid, jsonb) to authenticated;
grant execute on function public.add_approval_option(uuid, jsonb) to authenticated;
grant execute on function public.delete_approval_option(uuid) to authenticated;
grant execute on function public.send_approval(uuid) to authenticated;
grant execute on function public.respond_approval(uuid, uuid, public.approval_response, text) to authenticated;
grant execute on function public.change_approved_item(uuid, text, bigint) to authenticated;
grant execute on function public.list_approval_items(uuid) to authenticated;
grant execute on function public.get_approval_item(uuid) to authenticated;
