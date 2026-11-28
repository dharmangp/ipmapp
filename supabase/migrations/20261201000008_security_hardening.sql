-- Security hardening after the Stage 1 review.
-- 1. Only admins can grant/remove the admin role, change or remove an admin, change their own roles
--    (non-admins), or set permission overrides.
-- 2. Admin-count checks lock the firm row so two concurrent demotions cannot leave zero admins.
-- 3. Internal helpers are no longer callable by clients; new functions are not exposed by default.
-- 4. The sign-up bootstrap is idempotent on "a firm I created", not "any membership".
-- 5. Extending a trial is refused for active and free-forever firms.

-- ---------- 1 + 2: member management ----------

create or replace function public.invite_member(p_firm_id uuid, p_email text, p_phone text, p_roles public.app_role[])
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
  v_phone text;
  v_user uuid;
  v_invitation uuid;
begin
  if not public.has_permission(p_firm_id, 'members.manage') then
    raise exception 'not_authorized';
  end if;
  if 'admin' = any (coalesce(p_roles, '{}')) and not public.has_role(p_firm_id, '{admin}') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);

  if nullif(trim(coalesce(p_phone, '')), '') is not null then
    v_phone := public.normalize_in_phone(p_phone);
  end if;
  if (v_email is null and v_phone is null) or p_roles is null or cardinality(p_roles) = 0 then
    raise exception 'invalid_input';
  end if;
  if v_email is not null and v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'invalid_input';
  end if;

  select u.id into v_user
  from auth.users u
  where (v_email is not null and lower(u.email) = v_email and u.email_confirmed_at is not null)
     or (v_phone is not null and u.phone = substr(v_phone, 2) and u.phone_confirmed_at is not null)
  limit 1;

  -- An existing admin's roles may only be changed by an admin.
  if v_user is not null and not public.has_role(p_firm_id, '{admin}') and exists (
    select 1 from public.firm_memberships
    where firm_id = p_firm_id and user_id = v_user and status = 'active' and 'admin' = any (roles)
  ) then
    raise exception 'not_authorized';
  end if;

  if p_roles && public.core_roles() and not exists (
    select 1 from public.firm_memberships
    where firm_id = p_firm_id and user_id = v_user and status = 'active' and roles && public.core_roles()
  ) then
    perform public.assert_core_seat_available(p_firm_id);
  end if;

  insert into public.invitations (firm_id, email, phone, roles, invited_by)
  values (p_firm_id, v_email, v_phone, p_roles, auth.uid())
  returning id into v_invitation;

  if v_user is not null then
    perform public.upsert_membership(p_firm_id, v_user, p_roles);
    update public.invitations set accepted_at = now(), accepted_by = v_user where id = v_invitation;
  end if;

  return v_invitation;
end;
$$;

create or replace function public.update_member_roles(p_firm_id uuid, p_user_id uuid, p_roles public.app_role[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old public.app_role[];
  v_is_admin boolean := public.has_role(p_firm_id, '{admin}');
begin
  if not public.has_permission(p_firm_id, 'members.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  if p_roles is null or cardinality(p_roles) = 0 then
    raise exception 'invalid_input';
  end if;

  -- Serialise admin changes per firm (see last_admin check below).
  perform 1 from public.firms where id = p_firm_id for update;

  select roles into v_old
  from public.firm_memberships
  where firm_id = p_firm_id and user_id = p_user_id and status = 'active';
  if v_old is null then
    raise exception 'invalid_input';
  end if;

  if not v_is_admin and (
       p_user_id = auth.uid()
    or 'admin' = any (v_old)
    or 'admin' = any (p_roles)
  ) then
    raise exception 'not_authorized';
  end if;

  if 'admin' = any (v_old) and not 'admin' = any (p_roles) and public.active_admin_count(p_firm_id) <= 1 then
    raise exception 'last_admin';
  end if;
  if p_roles && public.core_roles() and not v_old && public.core_roles() then
    perform public.assert_core_seat_available(p_firm_id);
  end if;

  update public.firm_memberships set roles = p_roles
  where firm_id = p_firm_id and user_id = p_user_id;
end;
$$;

create or replace function public.remove_member(p_firm_id uuid, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_roles public.app_role[];
begin
  if not public.has_permission(p_firm_id, 'members.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);

  perform 1 from public.firms where id = p_firm_id for update;

  select roles into v_roles
  from public.firm_memberships
  where firm_id = p_firm_id and user_id = p_user_id and status = 'active';
  if v_roles is null then
    raise exception 'invalid_input';
  end if;
  if 'admin' = any (v_roles) and not public.has_role(p_firm_id, '{admin}') then
    raise exception 'not_authorized';
  end if;
  if 'admin' = any (v_roles) and public.active_admin_count(p_firm_id) <= 1 then
    raise exception 'last_admin';
  end if;

  update public.firm_memberships set status = 'removed'
  where firm_id = p_firm_id and user_id = p_user_id;
end;
$$;

-- Permission overrides are an admin-only setting (spec §6.2).
create or replace function public.set_role_permission(p_firm_id uuid, p_role public.app_role, p_key text, p_allowed boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_role(p_firm_id, '{admin}') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  if p_role = 'admin' or p_allowed is null
     or not exists (select 1 from public.permission_catalog where key = p_key) then
    raise exception 'invalid_input';
  end if;

  insert into public.role_permissions (firm_id, role, permission_key, allowed)
  values (p_firm_id, p_role, p_key, p_allowed)
  on conflict (firm_id, role, permission_key) do update set allowed = excluded.allowed;
end;
$$;

-- ---------- 4: bootstrap ----------

create or replace function public.bootstrap_firm_from_signup()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_meta jsonb;
  v_existing uuid;
begin
  if auth.uid() is null then
    raise exception 'not_authorized';
  end if;

  perform pg_advisory_xact_lock(hashtext('bootstrap:' || auth.uid()::text));

  -- Idempotent on "a firm I created" (also covers an owner later removed by a co-admin).
  select id into v_existing
  from public.firms
  where created_by = auth.uid()
  order by created_at, id
  limit 1;
  if v_existing is not null then
    return v_existing;
  end if;

  select raw_user_meta_data into v_meta from auth.users where id = auth.uid();
  if coalesce(trim(v_meta ->> 'firm_name'), '') = '' then
    return null;
  end if;

  return public.create_firm(v_meta ->> 'firm_name', v_meta ->> 'gstin');
end;
$$;

-- ---------- 5: extend trial ----------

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
  where id = p_firm_id and status in ('trial', 'past_due', 'suspended');
  if not found then
    raise exception 'invalid_input';
  end if;
end;
$$;

-- ---------- 3: function privileges ----------
-- Nothing in public is executable by anon; authenticated gets only client RPCs and RLS helpers.

revoke execute on all functions in schema public from public, anon, authenticated;

alter default privileges for role postgres in schema public revoke execute on functions from public;
alter default privileges for role postgres in schema public revoke execute on functions from anon, authenticated;

-- RLS policy helpers (evaluated as the caller).
grant execute on function public.is_platform_admin() to authenticated;
grant execute on function public.my_roles(uuid) to authenticated;
grant execute on function public.is_firm_member(uuid) to authenticated;
grant execute on function public.has_role(uuid, public.app_role[]) to authenticated;
grant execute on function public.has_permission(uuid, text) to authenticated;
grant execute on function public.shares_firm_with(uuid) to authenticated;

-- Pure validators.
grant execute on function public.is_valid_gstin(text) to authenticated;
grant execute on function public.normalize_in_phone(text) to authenticated;

-- Client RPCs (each checks the caller itself).
grant execute on function public.create_firm(text, text) to authenticated;
grant execute on function public.bootstrap_firm_from_signup() to authenticated;
grant execute on function public.update_firm_profile(uuid, text, text) to authenticated;
grant execute on function public.firm_status_summary(uuid) to authenticated;
grant execute on function public.invite_member(uuid, text, text, public.app_role[]) to authenticated;
grant execute on function public.accept_pending_invitations() to authenticated;
grant execute on function public.update_member_roles(uuid, uuid, public.app_role[]) to authenticated;
grant execute on function public.remove_member(uuid, uuid) to authenticated;
grant execute on function public.set_role_permission(uuid, public.app_role, text, boolean) to authenticated;
grant execute on function public.list_firm_members(uuid) to authenticated;
grant execute on function public.cancel_invitation(uuid) to authenticated;

-- Owner console (each starts with assert_platform_admin()).
grant execute on function public.admin_list_firms() to authenticated;
grant execute on function public.admin_set_firm_status(uuid, public.firm_status) to authenticated;
grant execute on function public.admin_extend_trial(uuid, int) to authenticated;
grant execute on function public.admin_set_plan(uuid, text, int, int) to authenticated;
grant execute on function public.admin_export_firm(uuid) to authenticated;
grant execute on function public.admin_set_platform_setting(text, jsonb) to authenticated;
