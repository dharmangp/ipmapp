-- Daily plan: who works at which site; double bookings are listed for planners.

-- Replaces the project's bookings for the date. p_entries: [{worker_id} | {contractor_id} | {chowk_trade, chowk_count}, note?].
create or replace function public.set_day_plan(p_firm uuid, p_date date, p_project uuid, p_entries jsonb)
returns int language plpgsql security definer set search_path = ''
as $$
declare
  e jsonb;
  v_worker uuid;
  v_contractor uuid;
  v_trade text;
  v_count int;
  n int := 0;
begin
  if public.project_firm(p_project) is distinct from p_firm or not public.can_view_project(p_project)
     or not public.has_permission(p_firm, 'plan.manage') then
    raise exception 'not_authorized';
  end if;
  perform public.assert_firm_writable(p_firm, false);
  if p_date is null or jsonb_typeof(p_entries) is distinct from 'array' then
    raise exception 'invalid_input';
  end if;
  delete from public.work_plans where project_id = p_project and date = p_date;
  for e in select * from jsonb_array_elements(p_entries) loop
    v_worker := public.try_uuid(e ->> 'worker_id');
    v_contractor := public.try_uuid(e ->> 'contractor_id');
    v_trade := nullif(trim(coalesce(e ->> 'chowk_trade', '')), '');
    begin
      v_count := nullif(e ->> 'chowk_count', '')::int;
    exception when others then
      raise exception 'invalid_input';
    end;
    if num_nonnulls(v_worker, v_contractor, v_trade) <> 1 or (v_trade is not null and coalesce(v_count, 0) < 1)
       or (v_worker is not null and public.person_firm(v_worker, null) is distinct from p_firm)
       or (v_contractor is not null and public.person_firm(null, v_contractor) is distinct from p_firm) then
      raise exception 'invalid_input';
    end if;
    insert into public.work_plans (firm_id, date, project_id, worker_id, contractor_id, chowk_trade, chowk_count, note, created_by)
    values (p_firm, p_date, p_project, v_worker, v_contractor, v_trade, case when v_trade is not null then v_count end,
            nullif(trim(coalesce(e ->> 'note', '')), ''), auth.uid());
    n := n + 1;
  end loop;
  return n;
end;
$$;

-- Bookings for a date: planners see projects they can view; a worker or contractor sees their own.
create or replace function public.day_plan(p_firm uuid, p_date date)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_core boolean := public.is_core_member(p_firm);
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select to_jsonb(w) || jsonb_build_object(
    'project_name', p.name,
    'person_name', coalesce((select name from public.workers where id = w.worker_id),
                            (select name from public.contractors where id = w.contractor_id)))
  from public.work_plans w join public.projects p on p.id = w.project_id
  where w.firm_id = p_firm and w.date = p_date
    and ((v_core and public.can_view_project(w.project_id)) or public.is_person_self(w.worker_id, w.contractor_id))
  order by p.name, w.chowk_trade nulls first;
end;
$$;

create or replace function public.plan_conflicts(p_firm uuid, p_date date)
returns table (worker_id uuid, contractor_id uuid, name text, project_names text[])
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_core_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select w.worker_id, w.contractor_id,
         coalesce((select x.name from public.workers x where x.id = w.worker_id),
                  (select c.name from public.contractors c where c.id = w.contractor_id)),
         array_agg(distinct p.name order by p.name)
  from public.work_plans w join public.projects p on p.id = w.project_id
  where w.firm_id = p_firm and w.date = p_date and w.chowk_trade is null
  group by w.worker_id, w.contractor_id
  having count(distinct w.project_id) > 1;
end;
$$;

grant execute on function public.set_day_plan(uuid, date, uuid, jsonb) to authenticated;
grant execute on function public.day_plan(uuid, date) to authenticated;
grant execute on function public.plan_conflicts(uuid, date) to authenticated;
