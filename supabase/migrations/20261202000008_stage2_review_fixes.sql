-- Stage 2 review fixes.
-- 1. Snag/issue status changes by owner/creator require current project membership.
-- 2. Scheduling follows dependencies in any position order (repeat passes until stable).
-- 3. Budget and variation amounts only for managers or holders of money.view.
-- 4. Moving a project's start date moves its whole plan by the same number of days.

-- ---------- 1 ----------

create or replace function public.set_snag_status(p_snag_id uuid, p_status public.snag_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  s public.snags;
begin
  select * into s from public.snags where id = p_snag_id;
  if s.id is null or not ((s.owner_id = auth.uid() and public.is_project_member(s.project_id))
                          or public.can_update_activity(s.activity_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(s.firm_id, public.caller_is_free_role(s.firm_id));
  update public.snags set
    status = p_status,
    closed_at = case when p_status = 'closed' then now() end,
    closed_by = case when p_status = 'closed' then auth.uid() end
  where id = p_snag_id;
  if p_status = 'open' then
    perform public.revert_snag_rectification(s.project_id);
  end if;
end;
$$;

create or replace function public.set_issue_status(p_issue_id uuid, p_status public.issue_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  i public.issues;
begin
  select * into i from public.issues where id = p_issue_id;
  if i.id is null or not (((i.owner_id = auth.uid() or i.created_by = auth.uid()) and public.is_project_member(i.project_id))
                          or public.can_manage_project(i.project_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(i.firm_id, public.caller_is_free_role(i.firm_id));
  update public.issues set status = p_status, closed_at = case when p_status = 'closed' then now() end
  where id = p_issue_id;
end;
$$;

-- ---------- 2 ----------

-- Starts every activity at the project start, then pushes each one after its latest non-skipped
-- dependency, repeating until nothing moves (at most one pass per activity; dependencies have no loops).
create or replace function public.schedule_project(p_project_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_start date := (select start_date from public.projects where id = p_project_id);
  v_passes int := (select count(*) from public.activities where project_id = p_project_id);
  v_rows int;
begin
  update public.activities
  set planned_start = v_start, planned_end = v_start + default_days - 1, updated_at = now()
  where project_id = p_project_id;

  for i in 1..greatest(v_passes, 1) loop
    with need as (
      select d.activity_id, max(p.planned_end) + 1 as new_start
      from public.activity_dependencies d
      join public.activities p on p.id = d.depends_on_id
      where d.project_id = p_project_id and p.status <> 'skipped'
      group by d.activity_id
    )
    update public.activities s
    set planned_start = greatest(v_start, need.new_start),
        planned_end = greatest(v_start, need.new_start) + s.default_days - 1,
        updated_at = now()
    from need
    where s.id = need.activity_id and s.planned_start < greatest(v_start, need.new_start);
    get diagnostics v_rows = row_count;
    exit when v_rows = 0;
  end loop;
end;
$$;

-- ---------- 3 ----------

create or replace function public.can_view_project_money(p_project_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select public.can_manage_project(p_project_id)
      or public.has_permission(public.project_firm(p_project_id), 'money.view')
      or public.is_platform_admin();
$$;

drop policy variations_select on public.variations;
create policy variations_select on public.variations for select to authenticated
  using (public.can_view_project(project_id) and public.can_view_project_money(project_id));

create or replace function public.create_variation(p_project_id uuid, p_title text, p_description text,
                                                   p_amount_paise bigint, p_activity_id uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_can_manage(p_project_id);
  v_id uuid;
begin
  if char_length(trim(coalesce(p_title, ''))) not between 1 and 200 or p_amount_paise is null
     or (p_activity_id is not null and not exists (select 1 from public.activities
                                                   where id = p_activity_id and project_id = p_project_id)) then
    raise exception 'invalid_input';
  end if;
  insert into public.variations (firm_id, project_id, activity_id, title, description, amount_paise, created_by)
  values (v_firm, p_project_id, p_activity_id, trim(p_title), nullif(trim(coalesce(p_description, '')), ''), p_amount_paise, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.get_project(p_project_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v jsonb;
  v_money boolean;
begin
  if not public.can_view_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  v_money := public.can_view_project_money(p_project_id);
  select to_jsonb(p) || jsonb_build_object(
      'budget_paise', case when v_money then p.budget_paise end,
      'can_view_money', v_money,
      'pct_complete', public.project_progress(p.id),
      'health', public.project_health(p.id),
      'can_manage', public.can_manage_project(p.id),
      'members', coalesce((
        select jsonb_agg(jsonb_build_object('user_id', pm.user_id, 'full_name', pr.full_name, 'email', pr.email,
                                            'phone', pr.phone, 'roles', fm.roles) order by lower(coalesce(pr.full_name, pr.email, '')))
        from public.project_members pm
        left join public.profiles pr on pr.id = pm.user_id
        left join public.firm_memberships fm on fm.firm_id = pm.firm_id and fm.user_id = pm.user_id
        where pm.project_id = p.id), '[]'),
      'phases', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', ph.id, 'name', ph.name, 'position', ph.position,
          'activities', coalesce((
            select jsonb_agg(to_jsonb(a) || jsonb_build_object('depends_on', coalesce((
                select jsonb_agg(d.depends_on_id) from public.activity_dependencies d where d.activity_id = a.id), '[]'))
              order by coalesce(pa.position, a.position), a.parent_id nulls first, a.position)
            from public.activities a
            left join public.activities pa on pa.id = a.parent_id
            where a.phase_id = ph.id), '[]')) order by ph.position)
        from public.project_phases ph where ph.project_id = p.id), '[]'))
  into v
  from public.projects p where p.id = p_project_id;
  return v;
end;
$$;

-- ---------- 4 ----------

create or replace function public.update_project(p_project_id uuid, p_name text, p_details jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_name text := trim(coalesce(p_name, ''));
  v_old_start date;
  v_shift int;
  d jsonb;
begin
  if v_firm is null or not public.can_manage_project(p_project_id) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;
  d := public.normalized_project_details(coalesce(p_details, '{}'));
  select start_date into v_old_start from public.projects where id = p_project_id;
  v_shift := (d ->> 'start_date')::date - v_old_start;

  -- Moving the start moves the whole plan, so no activity is left before the new start.
  if v_shift <> 0 then
    update public.activities
    set planned_start = planned_start + v_shift, planned_end = planned_end + v_shift, updated_at = now()
    where project_id = p_project_id;
  end if;

  update public.projects set
    name = v_name, client_name = d ->> 'client_name', client_phone = d ->> 'client_phone',
    client_email = d ->> 'client_email', site_address = d ->> 'site_address',
    lat = (d ->> 'lat')::numeric, lng = (d ->> 'lng')::numeric, geofence_m = (d ->> 'geofence_m')::int,
    type = (d ->> 'type')::public.project_type, area_sqft = (d ->> 'area_sqft')::numeric,
    budget_paise = case when public.can_view_project_money(p_project_id) then (d ->> 'budget_paise')::bigint else budget_paise end,
    start_date = (d ->> 'start_date')::date,
    target_date = (d ->> 'target_date')::date
  where id = p_project_id;
end;
$$;

grant execute on function public.can_view_project_money(uuid) to authenticated;
