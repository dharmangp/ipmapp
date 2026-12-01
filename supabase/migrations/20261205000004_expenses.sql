-- Stage 5: expenses and petty cash. The expense id is made by the app, so slip photos are uploaded to
-- {firm}/expenses/{id}/ before the expense is recorded, and a retried call is a no-op.

-- Replaced by the spend migration: true when the project has a budget for the head and spend plus p_extra
-- would go over it.
create or replace function public.head_over_budget(p_project uuid, p_head uuid, p_extra bigint)
returns boolean language sql stable security definer set search_path = ''
as $$ select false $$;

-- Validates expense input against the caller and returns the row to store (status and people untouched).
create or replace function public.expense_from_input(p jsonb)
returns public.expenses language plpgsql stable security definer set search_path = ''
as $$
declare
  v jsonb := coalesce(p, '{}');
  e public.expenses;
  v_today date := public.ist_date(now());
  v_path text;
  v_photos text[];
begin
  e.id := public.try_uuid(v ->> 'id');
  e.project_id := public.try_uuid(v ->> 'project_id');
  e.firm_id := public.project_firm(e.project_id);
  if e.id is null or e.firm_id is null then
    raise exception 'invalid_input';
  end if;
  if not public.has_permission(e.firm_id, 'expenses.submit') or not public.can_view_project(e.project_id) then
    raise exception 'not_authorized';
  end if;
  begin
    e.cost_head_id := public.try_uuid(v ->> 'cost_head_id');
    e.amount_paise := (v ->> 'amount_paise')::bigint;
    e.spent_on := (v ->> 'spent_on')::date;
    e.description := trim(coalesce(v ->> 'description', ''));
    e.vendor_id := public.try_uuid(v ->> 'vendor_id');
    e.petty_cash := coalesce((v ->> 'petty_cash')::boolean, false);
    v_photos := coalesce(array(select jsonb_array_elements_text(coalesce(v -> 'photo_paths', '[]'::jsonb))), '{}');
  exception when others then
    raise exception 'invalid_input';
  end;
  if e.amount_paise is null or e.amount_paise <= 0 or e.spent_on is null
     or char_length(e.description) not between 1 and 300
     or not exists (select 1 from public.cost_heads where id = e.cost_head_id and firm_id = e.firm_id and active)
     or (e.vendor_id is not null and not exists (select 1 from public.vendors where id = e.vendor_id and firm_id = e.firm_id))
     or (e.petty_cash and cardinality(v_photos) = 0) then
    raise exception 'invalid_input';
  end if;
  foreach v_path in array v_photos loop
    if v_path not like e.firm_id::text || '/expenses/' || e.id::text || '/%'
       or not exists (select 1 from storage.objects where bucket_id = 'project-files' and name = v_path) then
      raise exception 'invalid_input';
    end if;
  end loop;
  if e.spent_on > v_today or e.spent_on < v_today - 90 then
    raise exception 'invalid_time';
  end if;
  e.photo_paths := v_photos;
  e.over_cap := coalesce(e.amount_paise > (select expense_cap_paise from public.firms where id = e.firm_id), false);
  e.over_budget := public.head_over_budget(e.project_id, e.cost_head_id, e.amount_paise);
  return e;
end;
$$;

-- p keys: id, project_id, cost_head_id, amount_paise, spent_on, description, vendor_id?, petty_cash, photo_paths.
create or replace function public.record_expense(p jsonb)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid := public.try_uuid(coalesce(p, '{}') ->> 'id');
  v_old public.expenses;
  e public.expenses;
begin
  select * into v_old from public.expenses where id = v_id;
  if v_old.id is not null then
    if v_old.submitted_by is distinct from auth.uid() then
      raise exception 'invalid_input';
    end if;
    return v_old.id;
  end if;
  e := public.expense_from_input(p);
  perform public.assert_firm_writable(e.firm_id, false);
  insert into public.expenses (id, firm_id, project_id, cost_head_id, amount_paise, spent_on, description, vendor_id, petty_cash,
                               photo_paths, status, submitted_by, over_budget, over_cap)
  values (e.id, e.firm_id, e.project_id, e.cost_head_id, e.amount_paise, e.spent_on, e.description, e.vendor_id, e.petty_cash,
          e.photo_paths, 'submitted', auth.uid(), e.over_budget, e.over_cap)
  on conflict (id) do nothing;
  return e.id;
end;
$$;

-- The submitter edits their own expense while it is still submitted.
create or replace function public.update_expense(p jsonb)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  v_old public.expenses;
  e public.expenses;
begin
  select * into v_old from public.expenses where id = public.try_uuid(coalesce(p, '{}') ->> 'id') for update;
  if v_old.id is null or v_old.submitted_by is distinct from auth.uid() then
    raise exception 'not_authorized';
  end if;
  if v_old.status <> 'submitted' then
    raise exception 'invalid_state';
  end if;
  e := public.expense_from_input(p);
  if e.firm_id <> v_old.firm_id then
    raise exception 'invalid_input';
  end if;
  perform public.assert_firm_writable(e.firm_id, false);
  update public.expenses set project_id = e.project_id, cost_head_id = e.cost_head_id, amount_paise = e.amount_paise,
    spent_on = e.spent_on, description = e.description, vendor_id = e.vendor_id, petty_cash = e.petty_cash,
    photo_paths = e.photo_paths, over_budget = e.over_budget, over_cap = e.over_cap
  where id = e.id;
end;
$$;

-- Approve or reject (a reason is required to reject). Nobody decides their own expense unless admin.
create or replace function public.decide_expense(p_expense uuid, p_approve boolean, p_reason text)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  e public.expenses;
begin
  select * into e from public.expenses where id = p_expense for update;
  if e.id is null or not public.has_permission(e.firm_id, 'approvals.approve')
     or (e.submitted_by = auth.uid() and not public.has_role(e.firm_id, '{admin}')) then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(e.firm_id, false);
  if e.status <> 'submitted' then
    raise exception 'invalid_state';
  end if;
  if p_approve is null or (not p_approve and char_length(coalesce(trim(p_reason), '')) = 0) then
    raise exception 'invalid_input';
  end if;
  update public.expenses
  set status = case when p_approve then 'approved'::public.expense_status else 'rejected' end,
      reject_reason = case when p_approve then null else trim(p_reason) end,
      decided_by = auth.uid(), decided_at = now()
  where id = e.id;
  if p_approve then
    update public.expenses set over_budget = public.head_over_budget(e.project_id, e.cost_head_id, 0) where id = e.id;
  end if;
end;
$$;

create or replace function public.add_petty_cash(p_firm uuid, p_user uuid, p_kind public.petty_move_kind, p_amount bigint,
                                                 p_on date, p_note text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_id uuid;
begin
  if not public.has_permission(p_firm, 'accounts.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  if p_kind is null or p_amount is null or p_amount <= 0 or p_on is null
     or not exists (select 1 from public.firm_memberships where firm_id = p_firm and user_id = p_user and status = 'active') then
    raise exception 'invalid_input';
  end if;
  insert into public.petty_cash_moves (firm_id, user_id, kind, amount_paise, on_date, note, created_by)
  values (p_firm, p_user, p_kind, p_amount, p_on, nullif(trim(coalesce(p_note, '')), ''), auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;

-- Top-ups − returns − petty-cash slips that were not rejected.
create or replace function public.petty_cash_balance(p_firm uuid, p_user uuid)
returns bigint language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm) or (p_user is distinct from auth.uid() and not public.has_permission(p_firm, 'accounts.manage')) then
    raise exception 'not_authorized';
  end if;
  return coalesce((select sum(case kind when 'topup' then amount_paise else -amount_paise end)
                   from public.petty_cash_moves where firm_id = p_firm and user_id = p_user), 0)
       - coalesce((select sum(amount_paise) from public.expenses
                   where firm_id = p_firm and submitted_by = p_user and petty_cash and status <> 'rejected'), 0);
end;
$$;

-- Filters: mine, to_approve (submitted by someone else, for approvers), all. Newest first.
create or replace function public.list_expenses(p_firm uuid, p_filter text)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select jsonb_build_object(
    'id', e.id, 'project_id', e.project_id, 'project_name', p.name, 'cost_head_id', e.cost_head_id, 'cost_head_name', h.name,
    'amount_paise', e.amount_paise, 'spent_on', e.spent_on, 'description', e.description, 'vendor_id', e.vendor_id,
    'vendor_name', v.name, 'petty_cash', e.petty_cash, 'photo_paths', to_jsonb(e.photo_paths), 'status', e.status,
    'submitted_by', e.submitted_by, 'submitted_by_name', pr.full_name, 'mine', e.submitted_by = auth.uid(),
    'reject_reason', e.reject_reason, 'over_budget', e.over_budget, 'over_cap', e.over_cap, 'created_at', e.created_at)
  from public.expenses e
  join public.projects p on p.id = e.project_id
  join public.cost_heads h on h.id = e.cost_head_id
  left join public.vendors v on v.id = e.vendor_id
  left join public.profiles pr on pr.id = e.submitted_by
  where e.firm_id = p_firm and public.can_view_expense(e.id)
    and case coalesce(p_filter, 'all')
          when 'mine' then e.submitted_by = auth.uid()
          when 'to_approve' then e.status = 'submitted' and e.submitted_by is distinct from auth.uid()
                                 and public.has_permission(p_firm, 'approvals.approve')
          else true end
  order by e.spent_on desc, e.created_at desc;
end;
$$;

grant execute on function public.record_expense(jsonb) to authenticated;
grant execute on function public.update_expense(jsonb) to authenticated;
grant execute on function public.decide_expense(uuid, boolean, text) to authenticated;
grant execute on function public.add_petty_cash(uuid, uuid, public.petty_move_kind, bigint, date, text) to authenticated;
grant execute on function public.petty_cash_balance(uuid, uuid) to authenticated;
grant execute on function public.list_expenses(uuid, text) to authenticated;
