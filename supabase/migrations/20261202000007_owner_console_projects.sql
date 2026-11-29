-- Active projects in the owner console and in the firm status summary.
-- The return columns change, so the functions are dropped and recreated (and re-granted).

drop function public.admin_list_firms();
create function public.admin_list_firms()
returns table (
  id uuid,
  name text,
  status public.firm_status,
  plan_id text,
  core_users int,
  active_projects int,
  members_total int,
  storage_bytes bigint,
  owner_email text,
  created_at timestamptz,
  trial_ends_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.assert_platform_admin();
  return query
  select
    f.id,
    f.name,
    f.status,
    f.plan_id,
    public.core_user_count(f.id),
    public.active_project_count(f.id),
    (select count(*)::int from public.firm_memberships m where m.firm_id = f.id and m.status = 'active'),
    coalesce((select sum((o.metadata ->> 'size')::bigint) from storage.objects o where o.name like f.id::text || '/%'), 0)::bigint,
    (select u.email::text from auth.users u where u.id = f.created_by),
    f.created_at,
    f.trial_ends_at
  from public.firms f
  order by f.created_at desc;
end;
$$;

drop function public.firm_status_summary(uuid);
create function public.firm_status_summary(p_firm_id uuid)
returns table (
  status public.firm_status,
  write_mode text,
  plan_id text,
  trial_ends_at timestamptz,
  grace_ends_at timestamptz,
  core_users int,
  core_user_limit int,
  active_projects int,
  active_project_limit int
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (public.is_firm_member(p_firm_id) or public.is_platform_admin()) then
    raise exception 'not_authorized';
  end if;
  return query
  select
    f.status,
    public.firm_write_mode(f.id),
    f.plan_id,
    f.trial_ends_at,
    case f.status
      when 'trial' then f.trial_ends_at + interval '30 days'
      when 'past_due' then f.past_due_since + interval '30 days'
    end,
    public.core_user_count(f.id),
    public.core_user_limit(f.id),
    public.active_project_count(f.id),
    public.active_project_limit(f.id)
  from public.firms f
  where f.id = p_firm_id;
end;
$$;

grant execute on function public.admin_list_firms() to authenticated;
grant execute on function public.firm_status_summary(uuid) to authenticated;
