-- Firm lifecycle: GSTIN validation, firm creation, sign-up bootstrap, write mode, seat counting.

create or replace function public.core_roles()
returns public.app_role[]
language sql
immutable
set search_path = ''
as $$
  select '{admin,project_manager,designer,purchase_manager,site_engineer,accountant,rider}'::public.app_role[];
$$;

-- GSTIN: format regex plus the mod-36 check character (15th) computed over characters 1-14.
create or replace function public.is_valid_gstin(p_gstin text)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  cs constant text := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  s int := 0;
  v int;
  p int;
begin
  if p_gstin is null or p_gstin !~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$' then
    return false;
  end if;
  for i in 1..14 loop
    v := strpos(cs, substr(p_gstin, i, 1)) - 1;
    p := v * (case when i % 2 = 0 then 2 else 1 end);
    s := s + p / 36 + p % 36;
  end loop;
  return substr(cs, ((36 - s % 36) % 36) + 1, 1) = substr(p_gstin, 15, 1);
end;
$$;

-- 'full' | 'free_roles_only' | 'none'; null when the firm does not exist.
create or replace function public.firm_write_mode(p_firm_id uuid, p_at timestamptz default now())
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case f.status
    when 'free_forever' then 'full'
    when 'active' then 'full'
    when 'trial' then
      case
        when p_at < f.trial_ends_at then 'full'
        when p_at < f.trial_ends_at + interval '30 days' then 'free_roles_only'
        else 'none'
      end
    when 'past_due' then
      case
        when p_at < coalesce(f.past_due_since, p_at) + interval '30 days' then 'free_roles_only'
        else 'none'
      end
    else 'none'
  end
  from public.firms f
  where f.id = p_firm_id;
$$;

create or replace function public.assert_firm_writable(p_firm_id uuid, p_free_role_action boolean)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_mode text := public.firm_write_mode(p_firm_id);
begin
  if v_mode is null or v_mode = 'none' or (v_mode = 'free_roles_only' and not p_free_role_action) then
    raise exception 'firm_read_only';
  end if;
end;
$$;

create or replace function public.create_firm(p_name text, p_gstin text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_gstin text := nullif(upper(trim(coalesce(p_gstin, ''))), '');
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not_authorized';
  end if;
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;
  if v_gstin is not null and not public.is_valid_gstin(v_gstin) then
    raise exception 'invalid_gstin';
  end if;

  insert into public.firms (name, gstin, state_code, created_by)
  values (v_name, v_gstin, left(v_gstin, 2), auth.uid())
  returning id into v_id;

  insert into public.firm_memberships (firm_id, user_id, roles)
  values (v_id, auth.uid(), '{admin}');

  return v_id;
end;
$$;

-- Creates the firm named in sign-up metadata, once. Safe to call on every sign-in.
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

  -- Serialise concurrent calls for the same user (double tap, two devices).
  perform pg_advisory_xact_lock(hashtext('bootstrap:' || auth.uid()::text));

  if exists (select 1 from public.firm_memberships where user_id = auth.uid() and status = 'active') then
    select id into v_existing
    from public.firms
    where created_by = auth.uid()
    order by created_at, id
    limit 1;
    return v_existing;
  end if;

  select raw_user_meta_data into v_meta from auth.users where id = auth.uid();
  if coalesce(trim(v_meta ->> 'firm_name'), '') = '' then
    return null;
  end if;

  return public.create_firm(v_meta ->> 'firm_name', v_meta ->> 'gstin');
end;
$$;

create or replace function public.update_firm_profile(p_firm_id uuid, p_name text, p_gstin text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_gstin text := nullif(upper(trim(coalesce(p_gstin, ''))), '');
begin
  if not public.has_permission(p_firm_id, 'firm.settings') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm_id, false);
  if char_length(v_name) not between 2 and 120 then
    raise exception 'invalid_input';
  end if;
  if v_gstin is not null and not public.is_valid_gstin(v_gstin) then
    raise exception 'invalid_gstin';
  end if;

  update public.firms
  set name = v_name, gstin = v_gstin, state_code = left(v_gstin, 2)
  where id = p_firm_id;
end;
$$;

create or replace function public.core_user_count(p_firm_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int
  from public.firm_memberships
  where firm_id = p_firm_id and status = 'active' and roles && public.core_roles();
$$;

-- Null means unlimited (free-forever firms).
create or replace function public.core_user_limit(p_firm_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when f.status = 'free_forever' then null else p.core_user_limit + f.extra_core_users end
  from public.firms f
  join public.plans p on p.id = f.plan_id
  where f.id = p_firm_id;
$$;

create or replace function public.firm_status_summary(p_firm_id uuid)
returns table (
  status public.firm_status,
  write_mode text,
  plan_id text,
  trial_ends_at timestamptz,
  grace_ends_at timestamptz,
  core_users int,
  core_user_limit int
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
    public.core_user_limit(f.id)
  from public.firms f
  where f.id = p_firm_id;
end;
$$;
