-- Stage 7A: hourly growth reminders (lead follow-ups; overdue design approvals to the firm, with a reminder to the
-- client) and the overdue-approvals list for Home.

create or replace function public.raise_growth_alerts()
returns int language plpgsql security definer set search_path = ''
as $$
declare
  v_today date := public.ist_date(now());
  r record;
  v_user uuid;
  v_n int := 0;
begin
  -- Lead follow-ups due today or earlier, to the owner (or the creator), once per follow-up date.
  for r in select l.* from public.leads l
           where l.next_follow_up <= v_today and l.stage not in ('won', 'lost') and coalesce(l.owner_id, l.created_by) is not null loop
    if public.notify(r.firm_id, coalesce(r.owner_id, r.created_by), 'lead_follow_up', left('Follow up · ' || r.name, 200),
                     r.follow_up_note, '/leads/' || r.id, null, 'lead:' || r.id || ':' || r.next_follow_up) then
      v_n := v_n + 1;
    end if;
  end loop;

  -- Pending approvals past their due date: designers on the project and admins, plus a reminder to the client.
  for r in select i.*, p.name as project_name from public.approval_items i join public.projects p on p.id = i.project_id
           where i.status = 'pending' and i.due_date < v_today loop
    for v_user in
      select m.user_id from public.firm_memberships m
      where m.firm_id = r.firm_id and m.status = 'active'
        and ('admin' = any (m.roles)
             or (public.user_has_permission(r.firm_id, m.user_id, 'design.approvals')
                 and exists (select 1 from public.project_members pm where pm.project_id = r.project_id and pm.user_id = m.user_id)))
    loop
      if public.notify(r.firm_id, v_user, 'approval_overdue', left('Approval overdue · ' || r.title, 200),
                       r.project_name || ' · due ' || to_char(r.due_date, 'DD Mon'), '/approvals/' || r.id, r.project_id,
                       'appr_overdue:' || r.id || ':r' || r.revision) then
        v_n := v_n + 1;
      end if;
    end loop;
    for v_user in
      select pm.user_id from public.project_members pm join public.firm_memberships m
        on m.firm_id = r.firm_id and m.user_id = pm.user_id and m.status = 'active' and 'client' = any (m.roles)
      where pm.project_id = r.project_id
    loop
      if public.notify(r.firm_id, v_user, 'approval_pending', left('Reminder · approval needed · ' || r.title, 200),
                       r.project_name, '/portal/approvals/' || r.id, r.project_id, 'appr_remind:' || r.id || ':r' || r.revision) then
        v_n := v_n + 1;
      end if;
    end loop;
  end loop;
  return v_n;
end;
$$;

create or replace function public.overdue_approvals(p_firm uuid)
returns setof jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_today date := public.ist_date(now());
begin
  if not (public.has_permission(p_firm, 'design.approvals') or public.has_permission(p_firm, 'approvals.approve')) then
    raise exception 'not_authorized';
  end if;
  return query
  select jsonb_build_object('id', i.id, 'project_id', i.project_id, 'project', p.name, 'title', i.title, 'due_date', i.due_date,
                            'days_overdue', v_today - i.due_date)
  from public.approval_items i join public.projects p on p.id = i.project_id
  where i.firm_id = p_firm and i.status = 'pending' and i.due_date < v_today and public.can_view_project(i.project_id)
  order by i.due_date, i.created_at;
end;
$$;

grant execute on function public.overdue_approvals(uuid) to authenticated;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('raise-growth-alerts', '23 * * * *', 'select public.raise_growth_alerts()');
  end if;
exception when others then
  raise notice 'pg_cron not scheduled: %', sqlerrm;
end;
$$;
