-- Stage 6: exception alerts. Off-site punches, missed punch-outs and low stock are raised by triggers as they
-- happen; budget crossed and overdue snags by an hourly sweep. Every alert carries a de-duplication key, so
-- each thing is raised once per recipient.

create or replace function public.person_name(p_worker uuid, p_contractor uuid)
returns text language sql stable security definer set search_path = ''
as $$ select coalesce((select name from public.workers where id = p_worker), (select name from public.contractors where id = p_contractor), '') $$;

create or replace function public.alert_off_site_punch()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid;
  v_project text := (select name from public.projects where id = new.project_id);
begin
  for v_user in select public.alert_recipients(new.firm_id, new.project_id, 'off_site_punch') loop
    perform public.notify(new.firm_id, v_user, 'off_site_punch', 'Off-site punch · ' || public.person_name(new.worker_id, new.contractor_id),
      coalesce(new.distance_m::text || ' m from ', 'Away from ') || v_project, '/labour?tab=today', new.project_id, 'off_site:' || new.id);
  end loop;
  return null;
end;
$$;
create trigger punches_alert_off_site after insert on public.punches
  for each row when (new.off_site) execute function public.alert_off_site_punch();

create or replace function public.alert_missed_punch_out()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid;
begin
  if tg_op = 'UPDATE' and old.day_type = 'missed_punch_out' then
    return null;
  end if;
  for v_user in select public.alert_recipients(new.firm_id, new.project_id, 'missed_punch_out') loop
    perform public.notify(new.firm_id, v_user, 'missed_punch_out', 'Missed punch-out · ' || public.person_name(new.worker_id, new.contractor_id),
      to_char(new.date, 'DD Mon YYYY') || coalesce(' · ' || (select name from public.projects where id = new.project_id), ''),
      '/labour?tab=today', new.project_id, 'missed:' || new.id);
  end loop;
  return null;
end;
$$;
create trigger attendance_days_alert_missed after insert or update of day_type on public.attendance_days
  for each row when (new.day_type = 'missed_punch_out') execute function public.alert_missed_punch_out();

-- Low stock: only when this movement takes the location from at/above its minimum to below it.
create or replace function public.alert_low_stock()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_min numeric;
  v_after numeric;
  v_user uuid;
  v_item text;
  v_unit text;
  v_loc text;
begin
  select min_qty into v_min from public.stock_thresholds
  where item_id = new.item_id and project_id is not distinct from new.project_id and store_id is not distinct from new.store_id;
  if v_min is null then
    return null;
  end if;
  v_after := public.stock_qty(new.item_id, new.project_id, new.store_id);
  if not (v_after - new.qty >= v_min and v_after < v_min) then
    return null;
  end if;
  select name, unit into v_item, v_unit from public.catalog_items where id = new.item_id;
  v_loc := public.location_name(new.project_id, new.store_id);
  for v_user in
    select public.alert_recipients(new.firm_id, new.project_id, 'low_stock')
    union
    select w.user_id from public.stock_watch w
    join public.firm_memberships m on m.firm_id = w.firm_id and m.user_id = w.user_id and m.status = 'active'
    where w.item_id = new.item_id and w.firm_id = new.firm_id
      and (new.project_id is null or public.user_sees_project(w.user_id, new.project_id))
  loop
    perform public.notify(new.firm_id, v_user, 'low_stock', 'Low stock · ' || v_item,
      v_loc || ': ' || trim(to_char(v_after, 'FM999999990.###')) || ' ' || coalesce(v_unit, '') || ' (min ' || trim(to_char(v_min, 'FM999999990.###')) || ')',
      '/materials?tab=stock', new.project_id, 'low:' || new.item_id || ':' || coalesce(new.project_id, new.store_id) || ':' || new.id);
  end loop;
  return null;
end;
$$;
create trigger stock_movements_alert_low after insert on public.stock_movements
  for each row when (new.qty < 0) execute function public.alert_low_stock();

-- Hourly sweep: heads over budget and overdue snags. Returns how many notifications it raised.
create or replace function public.raise_alerts()
returns int language plpgsql security definer set search_path = ''
as $$
declare
  r record;
  v_user uuid;
  v_n int := 0;
  v_today date := public.ist_date(now());
begin
  for r in
    select b.firm_id, b.project_id, b.cost_head_id, b.amount_paise, p.name as project, h.name as head,
           public.head_spent(b.project_id, b.cost_head_id) as spent
    from public.project_budgets b
    join public.projects p on p.id = b.project_id and p.status in ('planning', 'active', 'on_hold')
    join public.cost_heads h on h.id = b.cost_head_id
  loop
    continue when r.spent <= r.amount_paise;
    for v_user in select public.alert_recipients(r.firm_id, r.project_id, 'budget_crossed') loop
      if public.notify(r.firm_id, v_user, 'budget_crossed', 'Budget crossed · ' || r.project || ' · ' || r.head,
           'Spent ' || (r.spent / 100) || ' of ' || (r.amount_paise / 100) || ' rupees', '/projects/' || r.project_id || '?tab=money',
           r.project_id, 'budget:' || r.project_id || ':' || r.cost_head_id || ':' || r.amount_paise) then
        v_n := v_n + 1;
      end if;
    end loop;
  end loop;

  for r in
    select s.id, s.firm_id, s.project_id, s.title, s.owner_id, s.due_date, p.name as project
    from public.snags s join public.projects p on p.id = s.project_id
    where s.status = 'open' and s.due_date < v_today
  loop
    for v_user in
      select public.alert_recipients(r.firm_id, r.project_id, 'overdue_snag')
      union
      select m.user_id from public.firm_memberships m where m.firm_id = r.firm_id and m.user_id = r.owner_id and m.status = 'active'
    loop
      if public.notify(r.firm_id, v_user, 'overdue_snag', 'Overdue snag · ' || r.title,
           r.project || ' · due ' || to_char(r.due_date, 'DD Mon YYYY'), '/projects/' || r.project_id || '?tab=snags',
           r.project_id, 'snag:' || r.id) then
        v_n := v_n + 1;
      end if;
    end loop;
  end loop;
  return v_n;
end;
$$;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('raise-alerts', '17 * * * *', 'select public.raise_alerts()');
  end if;
exception when others then
  raise notice 'pg_cron not scheduled: %', sqlerrm;
end;
$$;
