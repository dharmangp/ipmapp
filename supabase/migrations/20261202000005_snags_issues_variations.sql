-- Snag list (activity 27) with the rule on Snag Rectification (28), issues, variations.

-- A new or reopened snag means Snag Rectification is no longer finished.
create or replace function public.revert_snag_rectification(p_project_id uuid)
returns void language sql security definer set search_path = ''
as $$
  update public.activities
  set status = 'in_progress', progress_pct = 90, actual_end = null, updated_at = now()
  where project_id = p_project_id and kind = 'snag_rectification' and status = 'done';
$$;

create or replace function public.assert_project_member_user(p_project_id uuid, p_user_id uuid)
returns void language plpgsql stable security definer set search_path = ''
as $$
begin
  if p_user_id is not null and not exists (
    select 1 from public.project_members where project_id = p_project_id and user_id = p_user_id) then
    raise exception 'invalid_input';
  end if;
end;
$$;

create or replace function public.create_snag(p_activity_id uuid, p_title text, p_room text, p_owner_id uuid, p_due_date date)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  a public.activities;
  v_id uuid;
begin
  select * into a from public.activities where id = p_activity_id;
  if a.id is null or not public.can_update_activity(p_activity_id) then
    raise exception 'not_authorized';
  end if;
  if a.kind <> 'snag_walkthrough' or char_length(trim(coalesce(p_title, ''))) not between 1 and 200 then
    raise exception 'invalid_input';
  end if;
  perform public.assert_firm_writable(a.firm_id, public.caller_is_free_role(a.firm_id));
  perform public.assert_project_member_user(a.project_id, p_owner_id);

  insert into public.snags (firm_id, project_id, activity_id, title, room, owner_id, due_date, created_by)
  values (a.firm_id, a.project_id, a.id, trim(p_title), nullif(trim(coalesce(p_room, '')), ''), p_owner_id, p_due_date, auth.uid())
  returning id into v_id;
  perform public.revert_snag_rectification(a.project_id);
  return v_id;
end;
$$;

create or replace function public.set_snag_status(p_snag_id uuid, p_status public.snag_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  s public.snags;
begin
  select * into s from public.snags where id = p_snag_id;
  if s.id is null or not (s.owner_id = auth.uid() or public.can_update_activity(s.activity_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(s.firm_id, public.caller_is_free_role(s.firm_id));
  update public.snags set
    status = p_status,
    closed_at = case when p_status = 'closed' then now() end,
    closed_by = case when p_status = 'closed' then auth.uid() end
  where id = p_snag_id;
  if p_status = 'open' then
    perform public.revert_snag_rectification(s.project_id);
  end if;
end;
$$;

create or replace function public.create_issue(p_project_id uuid, p_title text, p_description text,
                                               p_activity_id uuid default null, p_owner_id uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.project_firm(p_project_id);
  v_id uuid;
begin
  if v_firm is null or not (public.is_project_member(p_project_id) or public.can_manage_project(p_project_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(v_firm, public.caller_is_free_role(v_firm));
  if char_length(trim(coalesce(p_title, ''))) not between 1 and 200
     or (p_activity_id is not null and not exists (select 1 from public.activities
                                                   where id = p_activity_id and project_id = p_project_id)) then
    raise exception 'invalid_input';
  end if;
  perform public.assert_project_member_user(p_project_id, p_owner_id);
  insert into public.issues (firm_id, project_id, activity_id, title, description, owner_id, created_by)
  values (v_firm, p_project_id, p_activity_id, trim(p_title), nullif(trim(coalesce(p_description, '')), ''), p_owner_id, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.set_issue_status(p_issue_id uuid, p_status public.issue_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  i public.issues;
begin
  select * into i from public.issues where id = p_issue_id;
  if i.id is null or not (i.owner_id = auth.uid() or i.created_by = auth.uid() or public.can_manage_project(i.project_id)) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(i.firm_id, public.caller_is_free_role(i.firm_id));
  update public.issues set status = p_status, closed_at = case when p_status = 'closed' then now() end
  where id = p_issue_id;
end;
$$;

create or replace function public.create_variation(p_project_id uuid, p_title text, p_description text,
                                                   p_amount_paise bigint, p_activity_id uuid default null)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_firm uuid := public.assert_can_manage(p_project_id);
  v_id uuid;
begin
  if char_length(trim(coalesce(p_title, ''))) not between 1 and 200 or p_amount_paise is null
     or (p_activity_id is not null and not exists (select 1 from public.activities
                                                   where id = p_activity_id and project_id = p_project_id)) then
    raise exception 'invalid_input';
  end if;
  insert into public.variations (firm_id, project_id, activity_id, title, description, amount_paise, created_by)
  values (v_firm, p_project_id, p_activity_id, trim(p_title), nullif(trim(coalesce(p_description, '')), ''), p_amount_paise, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.set_variation_status(p_variation_id uuid, p_status public.variation_status)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_project uuid := (select project_id from public.variations where id = p_variation_id);
begin
  perform public.assert_can_manage(v_project);
  update public.variations
  set status = p_status, decided_at = case when p_status in ('approved', 'rejected') then now() end
  where id = p_variation_id;
end;
$$;

grant execute on function public.create_snag(uuid, text, text, uuid, date) to authenticated;
grant execute on function public.set_snag_status(uuid, public.snag_status) to authenticated;
grant execute on function public.create_issue(uuid, text, text, uuid, uuid) to authenticated;
grant execute on function public.set_issue_status(uuid, public.issue_status) to authenticated;
grant execute on function public.create_variation(uuid, text, text, bigint, uuid) to authenticated;
grant execute on function public.set_variation_status(uuid, public.variation_status) to authenticated;
