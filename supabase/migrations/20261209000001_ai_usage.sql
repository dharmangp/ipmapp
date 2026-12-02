-- Stage 8: AI usage limits and logging. Each plan has a monthly AI request limit (IST calendar month) that the
-- owner sets; every request reserves a row in ai_usage before Claude is called and records its tokens after.

alter table public.plans add column ai_monthly_limit int not null default 0 check (ai_monthly_limit between 0 and 100000);
update public.plans set ai_monthly_limit = case id when 'starter' then 100 when 'growth' then 300 when 'scale' then 1000 else 0 end;

create type public.ai_feature as enum ('project_setup', 'dpr', 'bill', 'material', 'ask');

create table public.ai_usage (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references public.firms (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  feature public.ai_feature not null,
  model text,
  input_tokens int,
  output_tokens int,
  ok boolean not null default false,
  created_at timestamptz not null default now()
);
create index ai_usage_firm_idx on public.ai_usage (firm_id, created_at);

alter table public.ai_usage enable row level security;
revoke insert, update, delete, truncate on public.ai_usage from anon, authenticated;
create policy ai_usage_select on public.ai_usage for select to authenticated
  using (public.has_permission(firm_id, 'firm.settings'));

create or replace function public.ai_month_start()
returns timestamptz language sql stable set search_path = ''
as $$ select date_trunc('month', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' $$;

create or replace function public.ai_used_this_month(p_firm uuid)
returns int language sql stable security definer set search_path = ''
as $$ select count(*)::int from public.ai_usage where firm_id = p_firm and created_at >= public.ai_month_start() $$;

create or replace function public.ai_begin(p_firm uuid, p_feature public.ai_feature)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_limit int;
  v_id uuid;
  v_ok boolean := public.is_firm_member(p_firm);
begin
  perform 1 from public.firms where id = p_firm for update; -- serialise the limit check per firm
  if p_feature = 'project_setup' then
    v_ok := v_ok and public.has_permission(p_firm, 'projects.create');
  elsif p_feature = 'bill' then
    v_ok := v_ok and (public.has_permission(p_firm, 'accounts.manage') or public.has_permission(p_firm, 'materials.buy'));
  elsif p_feature = 'material' then
    v_ok := v_ok and (public.has_permission(p_firm, 'materials.request') or public.has_permission(p_firm, 'materials.photo_request'));
  end if;
  if not v_ok then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  select p.ai_monthly_limit into v_limit from public.firms f join public.plans p on p.id = f.plan_id where f.id = p_firm;
  if public.ai_used_this_month(p_firm) >= coalesce(v_limit, 0) then
    raise exception 'ai_limit_reached';
  end if;
  insert into public.ai_usage (firm_id, user_id, feature) values (p_firm, auth.uid(), p_feature) returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.ai_finish(p_id uuid, p_model text, p_in int, p_out int, p_ok boolean)
returns void language sql security definer set search_path = ''
as $$
  update public.ai_usage set model = p_model, input_tokens = p_in, output_tokens = p_out, ok = coalesce(p_ok, false)
  where id = p_id;
$$;

create or replace function public.ai_usage_month(p_firm uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return jsonb_build_object('used', public.ai_used_this_month(p_firm),
    'limit', (select p.ai_monthly_limit from public.firms f join public.plans p on p.id = f.plan_id where f.id = p_firm));
end;
$$;

create or replace function public.admin_set_plan_ai_limit(p_plan text, p_limit int)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_old int;
begin
  perform public.assert_platform_admin();
  if p_limit is null or p_limit not between 0 and 100000 then
    raise exception 'invalid_input';
  end if;
  select ai_monthly_limit into v_old from public.plans where id = p_plan for update;
  if not found then
    raise exception 'invalid_input';
  end if;
  update public.plans set ai_monthly_limit = p_limit where id = p_plan;
  insert into public.audit_log (firm_id, actor_id, table_name, row_id, action, old_data, new_data)
  values (null, auth.uid(), 'plans', p_plan, 'update', jsonb_build_object('ai_monthly_limit', v_old), jsonb_build_object('ai_monthly_limit', p_limit));
end;
$$;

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
  trial_ends_at timestamptz,
  ai_used_month int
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
    f.trial_ends_at,
    public.ai_used_this_month(f.id)
  from public.firms f
  order by f.created_at desc;
end;
$$;

grant execute on function public.ai_begin(uuid, public.ai_feature) to authenticated;
grant execute on function public.ai_usage_month(uuid) to authenticated;
grant execute on function public.admin_set_plan_ai_limit(text, int) to authenticated;
grant execute on function public.admin_list_firms() to authenticated;
grant execute on function public.ai_finish(uuid, text, int, int, boolean) to service_role;
