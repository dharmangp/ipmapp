-- Team members: phone normalisation, invitations, role changes, removal, permission overrides.

-- Indian mobile numbers to E.164 '+91XXXXXXXXXX'. Accepts spaces, dashes, a leading 0, or a 91 prefix.
create or replace function public.normalize_in_phone(p_raw text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  d text := regexp_replace(coalesce(p_raw, ''), '[^0-9]', '', 'g');
begin
  if length(d) = 12 and left(d, 2) = '91' then
    d := substr(d, 3);
  elsif length(d) = 11 and left(d, 1) = '0' then
    d := substr(d, 2);
  end if;
  if d !~ '^[6-9][0-9]{9}$' then
    raise exception 'invalid_phone';
  end if;
  return '+91' || d;
end;
$$;

-- Core seats in use: active core members plus pending core invitations (so a firm cannot over-invite).
create or replace function public.core_seats_in_use(p_firm_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select public.core_user_count(p_firm_id)
       + (select count(*)::int from public.invitations
          where firm_id = p_firm_id and accepted_at is null and roles && public.core_roles());
$$;

create or replace function public.assert_core_seat_available(p_firm_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limit int := public.core_user_limit(p_firm_id);
begin
  if v_limit is not null and public.core_seats_in_use(p_firm_id) + 1 > v_limit then
    raise exception 'core_seat_limit_reached';
  end if;
end;
$$;

-- Adds a member, or merges roles into an existing membership (re-activating a removed one).
create or replace function public.upsert_membership(p_firm_id uuid, p_user_id uuid, p_roles public.app_role[])
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.firm_memberships (firm_id, user_id, roles)
  values (p_firm_id, p_user_id, p_roles)
  on conflict (firm_id, user_id) do update
  set roles = case
        when public.firm_memberships.status = 'removed' then excluded.roles
        else (select array_agg(distinct r order by r) from unnest(public.firm_memberships.roles || excluded.roles) as r)
      end,
      status = 'active';
$$;
revoke execute on function public.upsert_membership(uuid, uuid, public.app_role[]) from public, anon, authenticated;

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

  -- An existing account with a confirmed matching email or phone joins straight away.
  select u.id into v_user
  from auth.users u
  where (v_email is not null and lower(u.email) = v_email and u.email_confirmed_at is not null)
     or (v_phone is not null and u.phone = substr(v_phone, 2) and u.phone_confirmed_at is not null)
  limit 1;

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

-- Accepts every pending invitation that matches the caller's confirmed email or phone.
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
    select i.id, i.firm_id, i.roles
    from public.invitations i
    where i.accepted_at is null
      and ((v_email is not null and lower(i.email::text) = v_email)
        or (v_phone is not null and i.phone = v_phone))
    order by i.created_at
    for update
  loop
    perform public.upsert_membership(inv.firm_id, auth.uid(), inv.roles);
    update public.invitations set accepted_at = now(), accepted_by = auth.uid() where id = inv.id;
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

create or replace function public.active_admin_count(p_firm_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int from public.firm_memberships
  where firm_id = p_firm_id and status = 'active' and 'admin' = any (roles);
$$;

create or replace function public.update_member_roles(p_firm_id uuid, p_user_id uuid, p_roles public.app_role[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old public.app_role[];
begin
  if not public.has_permission(p_firm_id, 'members.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  if p_roles is null or cardinality(p_roles) = 0 then
    raise exception 'invalid_input';
  end if;

  select roles into v_old
  from public.firm_memberships
  where firm_id = p_firm_id and user_id = p_user_id and status = 'active';
  if v_old is null then
    raise exception 'invalid_input';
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

  select roles into v_roles
  from public.firm_memberships
  where firm_id = p_firm_id and user_id = p_user_id and status = 'active';
  if v_roles is null then
    raise exception 'invalid_input';
  end if;
  if 'admin' = any (v_roles) and public.active_admin_count(p_firm_id) <= 1 then
    raise exception 'last_admin';
  end if;

  update public.firm_memberships set status = 'removed'
  where firm_id = p_firm_id and user_id = p_user_id;
end;
$$;

create or replace function public.set_role_permission(p_firm_id uuid, p_role public.app_role, p_key text, p_allowed boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission(p_firm_id, 'members.manage') then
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
