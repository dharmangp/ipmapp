-- Stage 7A review fixes.
-- 1. Client-only members see only themselves among the firm's people (members list, memberships, profiles).
-- 2. The portal's firm preview carries money only for callers with money rights.
-- 3. Stage 2 member paths (uploads, issues, owners) are for staff members, not client-only members.
-- 4. Project comments are internal unless marked client-visible; the portal shows only those.
-- 5. Converting a lead never edits another person's invitation, and links only confirmed contacts.

-- A project member who is not client-only in the project's firm. Internal.
create or replace function public.is_staff_project_member(p_project uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select public.is_project_member(p_project) and not public.is_client_only(public.project_firm(p_project)) $$;

-- The caller shares a firm with p_user in which the caller is not client-only. Internal.
create or replace function public.shares_staff_firm_with(p_user uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.firm_memberships me join public.firm_memberships them on them.firm_id = me.firm_id
    where me.user_id = auth.uid() and me.status = 'active' and them.user_id = p_user and them.status = 'active'
      and me.roles <> '{client}'::public.app_role[])
$$;

grant execute on function public.is_client_only(uuid) to authenticated;
grant execute on function public.shares_staff_firm_with(uuid) to authenticated;

-- 1 ------------------------------------------------------------------------------------------------------------
drop policy profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.shares_staff_firm_with(id) or public.is_platform_admin());
drop policy firm_memberships_select on public.firm_memberships;
create policy firm_memberships_select on public.firm_memberships for select to authenticated
  using ((public.is_firm_member(firm_id) and (user_id = auth.uid() or not public.is_client_only(firm_id))) or public.is_platform_admin());


create or replace function public.list_firm_members(p_firm_id uuid)
returns table (
  user_id uuid,
  full_name text,
  email text,
  phone text,
  roles public.app_role[]
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if public.is_client_only(p_firm_id) then
    raise exception 'not_authorized';
  end if;
  if not (public.is_firm_member(p_firm_id) or public.is_platform_admin()) then
    raise exception 'not_authorized';
  end if;
  return query
  select m.user_id, p.full_name, p.email, p.phone, m.roles
  from public.firm_memberships m
  left join public.profiles p on p.id = m.user_id
  where m.firm_id = p_firm_id and m.status = 'active'
  order by lower(coalesce(p.full_name, p.email, p.phone, ''));
end;
$$;

-- 2 and 4 --------------------------------------------------------------------------------------------------------
create or replace function public.portal_project(p_project uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  p public.projects;
  v_money boolean;
begin
  perform public.assert_portal_reader(p_project);
  select * into p from public.projects where id = p_project;
  v_money := public.is_portal_client(p_project) or public.can_view_accounts(p.firm_id);
  return jsonb_build_object(
    'project', jsonb_build_object('id', p.id, 'name', p.name, 'status', p.status, 'start_date', p.start_date, 'target_date', p.target_date,
      'pct', public.project_progress(p.id),
      'firm_name', (select coalesce(legal_name, name) from public.firms where id = p.firm_id)),
    'phases', coalesce((select jsonb_agg(jsonb_build_object('name', ph.name,
        'pct', coalesce((select round(avg(a.progress_pct))::int from public.activities a
                         where a.phase_id = ph.id and a.parent_id is null and a.status <> 'skipped'), 0),
        'activities', coalesce((select jsonb_agg(jsonb_build_object('code', a.code, 'name', a.name, 'status', a.status,
                                  'planned_start', a.planned_start, 'planned_end', a.planned_end) order by a.position)
                                from public.activities a where a.phase_id = ph.id and a.parent_id is null), '[]'::jsonb))
        order by ph.position)
      from public.project_phases ph where ph.project_id = p.id), '[]'::jsonb),
    'upcoming', coalesce((select jsonb_agg(u) from (
        select jsonb_build_object('code', a.code, 'name', a.name, 'status', a.status, 'planned_start', a.planned_start,
                                  'planned_end', a.planned_end) u
        from public.activities a where a.project_id = p.id and a.parent_id is null and a.status not in ('done', 'skipped')
        order by a.planned_start, a.position limit 5) x), '[]'::jsonb),
    'photos', coalesce((select jsonb_agg(ph) from (
        select jsonb_build_object('path', f.path, 'caption', f.caption, 'created_at', f.created_at) ph
        from public.project_files f where f.project_id = p.id and f.kind = 'photo' and f.issue_id is null
        order by f.created_at desc limit 300) x), '[]'::jsonb),
    'reports', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'date', d.date) order by d.date desc)
      from public.dprs d where d.project_id = p.id and d.shared_with_client and d.status = 'submitted'), '[]'::jsonb),
    'money', case when v_money then jsonb_build_object(
      'invoices', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'number', i.number, 'kind', i.kind, 'issue_date', i.issue_date,
          'total_paise', i.total_paise, 'balance_paise', case when i.kind = 'tax_invoice' then public.invoice_balance(i.id) else 0 end,
          'public_token', i.public_token) order by i.issue_date desc, i.number desc)
        from public.sales_invoices i where i.project_id = p.id and i.status = 'issued'), '[]'::jsonb),
      'receipts', coalesce((select jsonb_agg(jsonb_build_object('received_on', r.received_on, 'amount_paise', r.amount_paise, 'mode', r.mode)
          order by r.received_on desc)
        from public.client_receipts r where r.project_id = p.id and not r.cancelled), '[]'::jsonb),
      'balance_due_paise', (select coalesce(sum(public.invoice_balance(i.id)), 0) from public.sales_invoices i
                            where i.project_id = p.id and i.status = 'issued' and i.kind = 'tax_invoice')) end,
    'variations', coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'title', v.title, 'description', v.description,
        'amount_paise', v.amount_paise, 'status', v.status, 'decided_via', v.decided_via, 'client_comment', v.client_comment,
        'decided_at', v.decided_at) order by v.created_at desc)
      from public.variations v where v.project_id = p.id), '[]'::jsonb),
    'snags', coalesce((select jsonb_agg(jsonb_build_object('title', s.title, 'room', s.room, 'status', s.status, 'due_date', s.due_date)
        order by s.status, s.created_at)
      from public.snags s where s.project_id = p.id), '[]'::jsonb),
    'signoffs', jsonb_build_object(
      'snag_list', (select jsonb_build_object('accepted', s.accepted, 'comment', s.comment, 'at', s.created_at,
                      'by_name', (select full_name from public.profiles where id = s.signed_by))
                    from public.client_signoffs s where s.project_id = p.id and s.kind = 'snag_list' order by s.created_at desc limit 1),
      'handover', (select jsonb_build_object('accepted', s.accepted, 'comment', s.comment, 'at', s.created_at,
                     'by_name', (select full_name from public.profiles where id = s.signed_by))
                   from public.client_signoffs s where s.project_id = p.id and s.kind = 'handover' order by s.created_at desc limit 1)),
    'open_snags', (select count(*) from public.snags s where s.project_id = p.id and s.status = 'open'),
    'approvals', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'title', i.title, 'room', i.room, 'category', i.category,
        'status', i.status, 'revision', i.revision, 'due_date', i.due_date)
        order by case i.status when 'pending' then 0 else 1 end, i.due_date nulls last, i.created_at)
      from public.approval_items i where i.project_id = p.id and i.status <> 'draft'), '[]'::jsonb),
    'comments', coalesce((select jsonb_agg(c order by c ->> 'created_at') from (
        select jsonb_build_object('author_name', (select full_name from public.profiles where id = pc.author_id), 'body', pc.body,
                                  'created_at', pc.created_at, 'mine', pc.author_id = auth.uid()) c
        from public.project_comments pc where pc.project_id = p.id and pc.client_visible order by pc.created_at desc limit 100) x), '[]'::jsonb));
end;
$$;

-- 3 ------------------------------------------------------------------------------------------------------------
create or replace function public.assert_project_member_user(p_project_id uuid, p_user_id uuid)
returns void language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_user_id is not null and not exists (
    select 1 from public.project_members pm where pm.project_id = p_project_id and pm.user_id = p_user_id
      and not exists (select 1 from public.firm_memberships m where m.firm_id = pm.firm_id and m.user_id = p_user_id
                      and m.roles = '{client}'::public.app_role[])) then
    raise exception 'invalid_input';
  end if;
end;
$$;

create or replace function public.create_issue(p_project_id uuid, p_title text, p_description text,
                                               p_activity_id uuid default null, p_owner_id uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_id uuid;
begin
  if v_firm is null or not (public.is_staff_project_member(p_project_id) or public.can_manage_project(p_project_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, public.caller_is_free_role(v_firm));
  if char_length(trim(coalesce(p_title, ''))) not between 1 and 200
     or (p_activity_id is not null and not exists (select 1 from public.activities
                                                   where id = p_activity_id and project_id = p_project_id)) then
    raise exception 'invalid_input';
  end if;
  perform public.assert_project_member_user(p_project_id, p_owner_id);
  insert into public.issues (firm_id, project_id, activity_id, title, description, owner_id, created_by)
  values (v_firm, p_project_id, p_activity_id, trim(p_title), nullif(trim(coalesce(p_description, '')), ''), p_owner_id, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.can_upload_to_project(p_project_id uuid)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_mode text;
begin
  if v_firm is null or not (public.is_staff_project_member(p_project_id) or public.can_manage_project(p_project_id)) then
    return false;
  end if;
  v_mode := public.firm_write_mode(v_firm);
  return v_mode = 'full' or (v_mode = 'free_roles_only' and public.caller_is_free_role(v_firm));
end;
$$;

-- 4 ------------------------------------------------------------------------------------------------------------
alter table public.project_comments add column client_visible boolean not null default false;
drop function public.add_comment(uuid, text);
create or replace function public.add_comment(p_project_id uuid, p_body text, p_client_visible boolean default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_id uuid;
begin
  if v_firm is null or not (public.is_project_member(p_project_id) or public.can_manage_project(p_project_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, public.caller_is_free_role(v_firm));
  if char_length(trim(coalesce(p_body, ''))) not between 1 and 4000 then
    raise exception 'invalid_input';
  end if;
  insert into public.project_comments (firm_id, project_id, author_id, body, client_visible)
  values (v_firm, p_project_id, auth.uid(), trim(p_body),
          case when public.is_client_only(v_firm) then true else coalesce(p_client_visible, false) end)
  returning id into v_id;
  return v_id;
end;
$$;
grant execute on function public.add_comment(uuid, text, boolean) to authenticated;

-- 5 ------------------------------------------------------------------------------------------------------------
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
      and ((l.phone is not null and u.phone_confirmed_at is not null and coalesce(u.phone, '') <> '' and '+' || ltrim(u.phone, '+') = l.phone)
           or (l.email is not null and u.email_confirmed_at is not null and lower(u.email) = lower(l.email::text)))
    limit 1;
    if v_user is not null then
      insert into public.project_members (project_id, firm_id, user_id) values (v_project, l.firm_id, v_user) on conflict do nothing;
    else
      select id into v_inv from public.invitations
      where firm_id = l.firm_id and accepted_at is null and roles = '{client}'::public.app_role[]
        and ((l.phone is not null and phone = l.phone) or (l.email is not null and lower(email::text) = lower(l.email::text)))
      order by created_at limit 1;
      if v_inv is not null then
        update public.invitations set project_ids = (select array_agg(distinct x) from unnest(project_ids || v_project) x)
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
