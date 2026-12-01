-- Stage 7A: CRM. Leads with a normalised-phone duplicate check, calls, follow-up views, CSV import/export,
-- WhatsApp message templates, and conversion into a project that links or invites the client.

-- Parses a lead payload into a row (no id, firm or stage). Phone is normalised; invalid_phone propagates. Internal.
create or replace function public.lead_from_input(p_firm uuid, p jsonb)
returns public.leads language plpgsql stable security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  l public.leads;
begin
  l.firm_id := p_firm;
  l.phone := case when nullif(trim(coalesce(v ->> 'phone', '')), '') is null then null else public.normalize_in_phone(v ->> 'phone') end;
  begin
    l.name := trim(coalesce(v ->> 'name', ''));
    l.email := nullif(lower(trim(coalesce(v ->> 'email', ''))), '');
    l.source := nullif(trim(coalesce(v ->> 'source', '')), '');
    l.project_type := nullif(v ->> 'project_type', '')::public.project_type;
    l.area_sqft := nullif(v ->> 'area_sqft', '')::numeric;
    l.budget_paise := nullif(v ->> 'budget_paise', '')::bigint;
    l.location := nullif(trim(coalesce(v ->> 'location', '')), '');
    l.tags := coalesce(array(select distinct trim(t) from jsonb_array_elements_text(coalesce(v -> 'tags', '[]'::jsonb)) t
                             where trim(t) <> ''), '{}');
    l.owner_id := public.try_uuid(v ->> 'owner_id');
    l.next_follow_up := nullif(v ->> 'next_follow_up', '')::date;
    l.follow_up_note := nullif(trim(coalesce(v ->> 'follow_up_note', '')), '');
  exception when others then
    raise exception 'invalid_input';
  end;
  if char_length(l.name) not between 1 and 120 or (l.area_sqft is not null and l.area_sqft <= 0)
     or (l.budget_paise is not null and l.budget_paise < 0)
     or (l.owner_id is not null and not exists (select 1 from public.firm_memberships
                                                where firm_id = p_firm and user_id = l.owner_id and status = 'active')) then
    raise exception 'invalid_input';
  end if;
  return l;
end;
$$;

create or replace function public.assert_leads_manager(p_firm uuid)
returns void language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_firm is null or not public.has_permission(p_firm, 'leads.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
end;
$$;

-- p keys: id?, name, phone, email, source, project_type, area_sqft, budget_paise, location, tags[], owner_id,
-- next_follow_up, follow_up_note.
create or replace function public.upsert_lead(p_firm uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid := public.try_uuid(p ->> 'id');
  l public.leads;
begin
  perform public.assert_leads_manager(p_firm);
  l := public.lead_from_input(p_firm, p);
  if l.phone is not null and exists (select 1 from public.leads where firm_id = p_firm and phone = l.phone and id is distinct from v_id) then
    raise exception 'duplicate_lead';
  end if;
  if v_id is null then
    insert into public.leads (firm_id, name, phone, email, source, project_type, area_sqft, budget_paise, location, tags, owner_id,
                              next_follow_up, follow_up_note, created_by)
    values (p_firm, l.name, l.phone, l.email, l.source, l.project_type, l.area_sqft, l.budget_paise, l.location, l.tags, l.owner_id,
            l.next_follow_up, l.follow_up_note, auth.uid())
    returning id into v_id;
  else
    update public.leads set name = l.name, phone = l.phone, email = l.email, source = l.source, project_type = l.project_type,
      area_sqft = l.area_sqft, budget_paise = l.budget_paise, location = l.location, tags = l.tags, owner_id = l.owner_id,
      next_follow_up = l.next_follow_up, follow_up_note = l.follow_up_note, updated_at = now()
    where id = v_id and firm_id = p_firm;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.set_lead_stage(p_lead uuid, p_stage public.lead_stage, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  l public.leads;
begin
  select * into l from public.leads where id = p_lead for update;
  perform public.assert_leads_manager(l.firm_id);
  if p_stage is null or (p_stage = 'lost' and char_length(trim(coalesce(p_reason, ''))) = 0) then
    raise exception 'invalid_input';
  end if;
  if l.project_id is not null and p_stage <> 'won' then
    raise exception 'invalid_state';
  end if;
  update public.leads set stage = p_stage, lost_reason = case when p_stage = 'lost' then trim(p_reason) end, updated_at = now()
  where id = p_lead;
end;
$$;

create or replace function public.log_lead_call(p_lead uuid, p_outcome public.call_outcome, p_note text, p_next_follow_up date)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  l public.leads;
  v_id uuid;
begin
  select * into l from public.leads where id = p_lead for update;
  perform public.assert_leads_manager(l.firm_id);
  if p_outcome is null then
    raise exception 'invalid_input';
  end if;
  insert into public.lead_calls (firm_id, lead_id, outcome, note, called_by)
  values (l.firm_id, p_lead, p_outcome, nullif(trim(coalesce(p_note, '')), ''), auth.uid())
  returning id into v_id;
  update public.leads set next_follow_up = coalesce(p_next_follow_up, next_follow_up),
    stage = case when stage = 'new' then 'contacted'::public.lead_stage else stage end, updated_at = now()
  where id = p_lead;
  return v_id;
end;
$$;

-- Views (IST today): today, tomorrow, overdue (before today, still open), open, all.
create or replace function public.list_leads(p_firm uuid, p_view text, p_stage public.lead_stage)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_today date := public.ist_date(now());
begin
  if not public.has_permission(p_firm, 'leads.manage') then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(l) || jsonb_build_object(
    'owner_name', (select full_name from public.profiles where id = l.owner_id),
    'calls', (select count(*) from public.lead_calls c where c.lead_id = l.id),
    'last_call', (select jsonb_build_object('outcome', c.outcome, 'at', c.created_at, 'note', c.note)
                  from public.lead_calls c where c.lead_id = l.id order by c.created_at desc limit 1))
  from public.leads l
  where l.firm_id = p_firm and (p_stage is null or l.stage = p_stage)
    and case coalesce(p_view, 'all')
          when 'today' then l.next_follow_up = v_today
          when 'tomorrow' then l.next_follow_up = v_today + 1
          when 'overdue' then l.next_follow_up < v_today and l.stage not in ('won', 'lost')
          when 'open' then l.stage not in ('won', 'lost')
          else true end
  order by l.next_follow_up asc nulls last, l.created_at desc;
end;
$$;

create or replace function public.list_lead_calls(p_lead uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.has_permission((select firm_id from public.leads where id = p_lead), 'leads.manage') then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(c) || jsonb_build_object('by_name', (select full_name from public.profiles where id = c.called_by))
  from public.lead_calls c where c.lead_id = p_lead order by c.created_at desc;
end;
$$;

-- Rows carry upsert_lead keys; each needs a name and a valid phone. Returns {inserted, duplicates:[{row, phone}], invalid:[row]}.
create or replace function public.import_leads(p_firm uuid, p_rows jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  r record;
  l public.leads;
  v_inserted int := 0;
  v_dups jsonb := '[]';
  v_invalid jsonb := '[]';
begin
  perform public.assert_leads_manager(p_firm);
  if jsonb_typeof(coalesce(p_rows, '[]'::jsonb)) <> 'array' then
    raise exception 'invalid_input';
  end if;
  for r in select value as v, ordinality - 1 as i from jsonb_array_elements(p_rows) with ordinality loop
    begin
      if nullif(trim(coalesce(r.v ->> 'phone', '')), '') is null then
        raise exception 'invalid_input';
      end if;
      l := public.lead_from_input(p_firm, r.v - 'id');
    exception when others then
      v_invalid := v_invalid || to_jsonb(r.i);
      continue;
    end;
    if exists (select 1 from public.leads where firm_id = p_firm and phone = l.phone) then
      v_dups := v_dups || jsonb_build_object('row', r.i, 'phone', l.phone);
      continue;
    end if;
    insert into public.leads (firm_id, name, phone, email, source, project_type, area_sqft, budget_paise, location, tags, owner_id,
                              next_follow_up, follow_up_note, created_by)
    values (p_firm, l.name, l.phone, l.email, l.source, l.project_type, l.area_sqft, l.budget_paise, l.location, l.tags, l.owner_id,
            l.next_follow_up, l.follow_up_note, auth.uid());
    v_inserted := v_inserted + 1;
  end loop;
  return jsonb_build_object('inserted', v_inserted, 'duplicates', v_dups, 'invalid', v_invalid);
end;
$$;

create or replace function public.export_leads(p_firm uuid)
returns setof jsonb language sql stable security definer set search_path = ''
as $$ select * from public.list_leads(p_firm, 'all', null) $$;

create or replace function public.upsert_message_template(p_firm uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid := public.try_uuid(p ->> 'id');
  v_name text := trim(coalesce(p ->> 'name', ''));
  v_body text := trim(coalesce(p ->> 'body', ''));
begin
  perform public.assert_leads_manager(p_firm);
  if char_length(v_name) not between 1 and 80 or char_length(v_body) not between 1 and 1000
     or exists (select 1 from public.message_templates where firm_id = p_firm and name = v_name and id is distinct from v_id) then
    raise exception 'invalid_input';
  end if;
  if v_id is null then
    insert into public.message_templates (firm_id, name, body) values (p_firm, v_name, v_body) returning id into v_id;
  else
    update public.message_templates set name = v_name, body = v_body where id = v_id and firm_id = p_firm;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.delete_message_template(p_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  perform public.assert_leads_manager((select firm_id from public.message_templates where id = p_id));
  delete from public.message_templates where id = p_id;
end;
$$;

-- Won lead → project (with the caller's projects.create right). The client is linked when a client member of the
-- firm has the lead's phone or email; otherwise a {client} invitation carries the project to their first sign-in.
create or replace function public.convert_lead(p_lead uuid, p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  l public.leads;
  v jsonb := coalesce(p, '{}');
  v_project uuid;
  v_user uuid;
  v_inv uuid;
begin
  select * into l from public.leads where id = p_lead for update;
  perform public.assert_leads_manager(l.firm_id);
  if l.project_id is not null then
    raise exception 'invalid_state';
  end if;
  v_project := public.create_project(l.firm_id, coalesce(nullif(trim(coalesce(v ->> 'name', '')), ''), l.name),
    jsonb_strip_nulls(jsonb_build_object('start_date', v ->> 'start_date', 'site_address', nullif(trim(coalesce(v ->> 'site_address', '')), ''),
      'client_name', l.name, 'client_phone', l.phone, 'client_email', l.email::text, 'type', l.project_type,
      'area_sqft', l.area_sqft, 'budget_paise', l.budget_paise)),
    public.try_uuid(v ->> 'template_id'));

  if l.phone is not null or l.email is not null then
    select m.user_id into v_user from public.firm_memberships m join auth.users u on u.id = m.user_id
    where m.firm_id = l.firm_id and m.status = 'active' and 'client' = any (m.roles)
      and ((l.phone is not null and coalesce(u.phone, '') <> '' and '+' || ltrim(u.phone, '+') = l.phone)
           or (l.email is not null and lower(u.email) = lower(l.email::text)))
    limit 1;
    if v_user is not null then
      insert into public.project_members (project_id, firm_id, user_id) values (v_project, l.firm_id, v_user) on conflict do nothing;
    else
      select id into v_inv from public.invitations
      where firm_id = l.firm_id and accepted_at is null
        and ((l.phone is not null and phone = l.phone) or (l.email is not null and lower(email::text) = lower(l.email::text)))
      order by created_at limit 1;
      if v_inv is not null then
        update public.invitations set project_ids = (select array_agg(distinct x) from unnest(project_ids || v_project) x),
          roles = (select array_agg(distinct r order by r) from unnest(roles || '{client}'::public.app_role[]) r)
        where id = v_inv;
      else
        insert into public.invitations (firm_id, email, phone, roles, invited_by, project_ids)
        values (l.firm_id, l.email, l.phone, '{client}', auth.uid(), array[v_project]);
      end if;
    end if;
  end if;

  update public.leads set stage = 'won', project_id = v_project, lost_reason = null, updated_at = now() where id = p_lead;
  return v_project;
end;
$$;

-- Redefined from Stage 1: an accepted invitation also adds the person to the projects it carries.
create or replace function public.accept_pending_invitations()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
  v_phone text;
  v_count int := 0;
  inv record;
begin
  if auth.uid() is null then
    raise exception 'not_authorized';
  end if;

  select
    case when u.email_confirmed_at is not null then lower(u.email) end,
    case when u.phone_confirmed_at is not null and coalesce(u.phone, '') <> '' then '+' || ltrim(u.phone, '+') end
  into v_email, v_phone
  from auth.users u
  where u.id = auth.uid();

  for inv in
    select i.id, i.firm_id, i.roles, i.project_ids
    from public.invitations i
    where i.accepted_at is null
      and ((v_email is not null and lower(i.email::text) = v_email)
        or (v_phone is not null and i.phone = v_phone))
    order by i.created_at
    for update
  loop
    perform public.upsert_membership(inv.firm_id, auth.uid(), inv.roles);
    insert into public.project_members (project_id, firm_id, user_id)
    select p.id, inv.firm_id, auth.uid() from public.projects p where p.id = any (inv.project_ids) and p.firm_id = inv.firm_id
    on conflict do nothing;
    update public.invitations set accepted_at = now(), accepted_by = auth.uid() where id = inv.id;
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

grant execute on function public.upsert_lead(uuid, jsonb) to authenticated;
grant execute on function public.set_lead_stage(uuid, public.lead_stage, text) to authenticated;
grant execute on function public.log_lead_call(uuid, public.call_outcome, text, date) to authenticated;
grant execute on function public.list_leads(uuid, text, public.lead_stage) to authenticated;
grant execute on function public.list_lead_calls(uuid) to authenticated;
grant execute on function public.import_leads(uuid, jsonb) to authenticated;
grant execute on function public.export_leads(uuid) to authenticated;
grant execute on function public.upsert_message_template(uuid, jsonb) to authenticated;
grant execute on function public.delete_message_template(uuid) to authenticated;
grant execute on function public.convert_lead(uuid, jsonb) to authenticated;
