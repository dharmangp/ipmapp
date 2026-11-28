-- Team screen support: list members with profile details; cancel a pending invitation.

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

create or replace function public.cancel_invitation(p_invitation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_firm uuid;
begin
  select firm_id into v_firm from public.invitations where id = p_invitation_id and accepted_at is null;
  if v_firm is null then
    raise exception 'invalid_input';
  end if;
  if not public.has_permission(v_firm, 'members.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, false);
  delete from public.invitations where id = p_invitation_id;
end;
$$;
