-- One-off, per environment (local, staging, production).
-- 1. Sign up in the app with the owner's email first.
-- 2. Edit the two values below.
-- 3. Run this whole script in the Supabase SQL editor (or psql) as postgres.
-- Result: the owner becomes a platform admin, and the owner's studio firm exists with status free_forever.
-- Safe to run again: it changes nothing that is already in place.

do $$
declare
  v_email  text := 'OWNER_EMAIL_HERE';
  v_studio text := 'STUDIO_NAME_HERE';
  v_owner  uuid;
  v_firm   uuid;
begin
  if v_email = 'OWNER_EMAIL_HERE' or v_studio = 'STUDIO_NAME_HERE' then
    raise exception 'Edit v_email and v_studio at the top of the script first';
  end if;

  select id into v_owner from auth.users where lower(email) = lower(v_email);
  if v_owner is null then
    raise exception 'No account for %. Sign up in the app first.', v_email;
  end if;

  insert into public.platform_admins (user_id) values (v_owner) on conflict do nothing;

  select f.id into v_firm
  from public.firms f
  join public.firm_memberships m on m.firm_id = f.id and m.user_id = v_owner and m.status = 'active'
  where f.name = v_studio
  limit 1;

  if v_firm is null then
    insert into public.firms (name, created_by, status) values (v_studio, v_owner, 'free_forever')
    returning id into v_firm;
    insert into public.firm_memberships (firm_id, user_id, roles) values (v_firm, v_owner, '{admin}');
  end if;

  update public.firms set status = 'free_forever', past_due_since = null where id = v_firm;

  raise notice 'Owner % is a platform admin. Studio "%" (%) is free_forever.', v_email, v_studio, v_firm;
end;
$$;
