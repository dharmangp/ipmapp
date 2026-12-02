-- Owner decision (2 Dec 2026): the AI features are removed from IPMAPP. This drops what Stage 8 added for them: the usage
-- log and limits, the AI proposal save and the owner's AI column. Kept: dprs.work_done (people type it by hand) and the
-- hidden projects.budget_paise column (a security fix).
drop function public.ai_begin(uuid, public.ai_feature);
drop function public.ai_finish(uuid, text, int, int, boolean);
drop function public.ai_usage_month(uuid);
drop function public.admin_set_plan_ai_limit(text, int);
drop function public.create_project_from_proposal(uuid, text, jsonb, jsonb);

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

drop function public.ai_used_this_month(uuid);
drop function public.ai_month_start();
drop table public.ai_usage;
drop type public.ai_feature;
alter table public.plans drop column ai_monthly_limit;

grant execute on function public.admin_list_firms() to authenticated;
