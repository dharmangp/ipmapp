-- Owner console: platform-admin-only RPCs to list and manage firms and platform settings.

create or replace function public.admin_list_firms()
returns table (
  id uuid,
  name text,
  status public.firm_status,
  plan_id text,
  core_users int,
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
    (select count(*)::int from public.firm_memberships m where m.firm_id = f.id and m.status = 'active'),
    coalesce((select sum((o.metadata ->> 'size')::bigint) from storage.objects o where o.name like f.id::text || '/%'), 0)::bigint,
    (select u.email::text from auth.users u where u.id = f.created_by),
    f.created_at,
    f.trial_ends_at
  from public.firms f
  order by f.created_at desc;
end;
$$;

create or replace function public.admin_set_firm_status(p_firm_id uuid, p_status public.firm_status)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_platform_admin();
  update public.firms
  set status = p_status,
      past_due_since = case when p_status = 'past_due' then coalesce(past_due_since, now()) end
  where id = p_firm_id;
  if not found then
    raise exception 'invalid_input';
  end if;
end;
$$;

create or replace function public.admin_extend_trial(p_firm_id uuid, p_days int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_platform_admin();
  if p_days is null or p_days not between 1 and 90 then
    raise exception 'invalid_input';
  end if;
  update public.firms
  set trial_ends_at = greatest(trial_ends_at, now()) + make_interval(days => p_days),
      status = 'trial',
      past_due_since = null
  where id = p_firm_id;
  if not found then
    raise exception 'invalid_input';
  end if;
end;
$$;

create or replace function public.admin_set_plan(p_firm_id uuid, p_plan_id text, p_extra_core_users int, p_extra_projects int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_platform_admin();
  if not exists (select 1 from public.plans where id = p_plan_id)
     or coalesce(p_extra_core_users, -1) < 0 or coalesce(p_extra_projects, -1) < 0 then
    raise exception 'invalid_input';
  end if;
  update public.firms
  set plan_id = p_plan_id, extra_core_users = p_extra_core_users, extra_projects = p_extra_projects
  where id = p_firm_id;
  if not found then
    raise exception 'invalid_input';
  end if;
end;
$$;

-- Every public table with a firm_id column, discovered at run time, so later stages are included automatically.
create or replace function public.admin_export_firm(p_firm_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
  v_rows jsonb;
  t record;
begin
  perform public.assert_platform_admin();

  select jsonb_build_object('firm', to_jsonb(f)) into v_result from public.firms f where f.id = p_firm_id;
  if v_result is null then
    raise exception 'invalid_input';
  end if;

  for t in
    select c.table_name
    from information_schema.columns c
    join information_schema.tables tb on tb.table_schema = c.table_schema and tb.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'firm_id' and tb.table_type = 'BASE TABLE'
    order by c.table_name
  loop
    execute format('select coalesce(jsonb_agg(to_jsonb(x)), ''[]''::jsonb) from public.%I x where x.firm_id = $1', t.table_name)
      into v_rows using p_firm_id;
    v_result := v_result || jsonb_build_object(t.table_name, v_rows);
  end loop;

  return v_result;
end;
$$;

create or replace function public.admin_set_platform_setting(p_key text, p_value jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_platform_admin();
  update public.platform_settings set value = p_value, updated_at = now() where key = p_key;
  if not found then
    raise exception 'invalid_input';
  end if;
end;
$$;
