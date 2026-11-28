-- Helper functions, row-level security, profile creation and audit triggers.

-- ---------- Helper functions (security definer: they read membership tables past RLS) ----------

create or replace function public.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.platform_admins where user_id = auth.uid());
$$;

-- The caller's roles in a firm, or null when not an active member.
create or replace function public.my_roles(p_firm_id uuid)
returns public.app_role[]
language sql
stable
security definer
set search_path = ''
as $$
  select roles from public.firm_memberships
  where firm_id = p_firm_id and user_id = auth.uid() and status = 'active';
$$;

create or replace function public.is_firm_member(p_firm_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.my_roles(p_firm_id) is not null;
$$;

create or replace function public.has_role(p_firm_id uuid, p_roles public.app_role[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(public.my_roles(p_firm_id) && p_roles, false);
$$;

-- Admin always has every permission. Otherwise a role grants a permission when its override
-- allows it, or (without an override) when the role is in the catalog's default_roles.
create or replace function public.has_permission(p_firm_id uuid, p_key text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_roles public.app_role[] := public.my_roles(p_firm_id);
begin
  if v_roles is null then
    return false;
  end if;
  if 'admin' = any (v_roles) then
    return true;
  end if;
  return exists (
    select 1
    from unnest(v_roles) as r(role)
    join public.permission_catalog c on c.key = p_key
    left join public.role_permissions o
      on o.firm_id = p_firm_id and o.role = r.role and o.permission_key = p_key
    where coalesce(o.allowed, r.role = any (c.default_roles))
  );
end;
$$;

-- True when the caller and p_user are active members of at least one common firm.
create or replace function public.shares_firm_with(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.firm_memberships me
    join public.firm_memberships them on them.firm_id = me.firm_id
    where me.user_id = auth.uid() and me.status = 'active'
      and them.user_id = p_user and them.status = 'active'
  );
$$;

create or replace function public.assert_platform_admin()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'not_authorized';
  end if;
end;
$$;

-- ---------- Profiles: created for every new auth user ----------

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, email, phone)
  values (
    new.id,
    new.raw_user_meta_data ->> 'full_name',
    new.email,
    case
      when coalesce(new.phone, '') <> '' then '+' || ltrim(new.phone, '+')
      else new.raw_user_meta_data ->> 'phone'
    end
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Audit ----------

create or replace function public.audit_row()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb := case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end;
  v_new jsonb := case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end;
  v_row jsonb := coalesce(v_new, v_old);
begin
  insert into public.audit_log (firm_id, actor_id, table_name, row_id, action, old_data, new_data)
  values (
    case when tg_table_name = 'firms' then (v_row ->> 'id')::uuid else (v_row ->> 'firm_id')::uuid end,
    auth.uid(),
    tg_table_name,
    coalesce(v_row ->> 'id', concat_ws(':', v_row ->> 'firm_id', v_row ->> 'role', v_row ->> 'permission_key')),
    tg_op,
    v_old,
    v_new
  );
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create trigger audit_firms after insert or update or delete on public.firms
  for each row execute function public.audit_row();
create trigger audit_firm_memberships after insert or update or delete on public.firm_memberships
  for each row execute function public.audit_row();
create trigger audit_invitations after insert or update or delete on public.invitations
  for each row execute function public.audit_row();
create trigger audit_role_permissions after insert or update or delete on public.role_permissions
  for each row execute function public.audit_row();

-- ---------- Row-level security ----------
-- Writes to these tables go through security-definer RPCs; only the policies below exist.

alter table public.profiles enable row level security;
alter table public.platform_admins enable row level security;
alter table public.plans enable row level security;
alter table public.firms enable row level security;
alter table public.firm_memberships enable row level security;
alter table public.invitations enable row level security;
alter table public.permission_catalog enable row level security;
alter table public.role_permissions enable row level security;
alter table public.platform_settings enable row level security;
alter table public.audit_log enable row level security;

create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.shares_firm_with(id) or public.is_platform_admin());
create policy profiles_update_self on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy platform_admins_select_self on public.platform_admins for select to authenticated
  using (user_id = auth.uid());

create policy plans_select on public.plans for select to authenticated using (true);

create policy firms_select on public.firms for select to authenticated
  using (public.is_firm_member(id) or public.is_platform_admin());

create policy firm_memberships_select on public.firm_memberships for select to authenticated
  using (public.is_firm_member(firm_id) or public.is_platform_admin());

create policy invitations_select on public.invitations for select to authenticated
  using (public.has_permission(firm_id, 'members.manage') or public.is_platform_admin());

create policy permission_catalog_select on public.permission_catalog for select to authenticated using (true);

create policy role_permissions_select on public.role_permissions for select to authenticated
  using (public.is_firm_member(firm_id) or public.is_platform_admin());

create policy platform_settings_select on public.platform_settings for select to authenticated
  using (public.is_platform_admin());

create policy audit_log_select on public.audit_log for select to authenticated
  using (public.has_role(firm_id, '{admin}') or public.is_platform_admin());
