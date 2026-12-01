-- Stage 6: the notification inbox and per-category preferences. notify() is the single way alerts reach
-- people: one row per recipient (de-duplicated by key), plus an email in the outbox when they asked for it.

insert into public.platform_settings (key, value) values ('app_url', '"http://localhost:3000"') on conflict (key) do nothing;

create or replace function public.html_escape(p text)
returns text language sql immutable set search_path = ''
as $$ select replace(replace(replace(coalesce(p, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;') $$;

-- Who gets an alert of p_kind about p_project: active members holding the category's permission (admins hold
-- all) who can see the project. Internal.
create or replace function public.alert_recipients(p_firm uuid, p_project uuid, p_kind public.alert_kind)
returns setof uuid language sql stable security definer set search_path = ''
as $$
  select m.user_id from public.firm_memberships m
  where m.firm_id = p_firm and m.status = 'active'
    and (p_project is null or public.user_sees_project(m.user_id, p_project))
    and case p_kind
          when 'budget_crossed' then public.user_has_permission(p_firm, m.user_id, 'budgets.manage')
                                     or public.user_has_permission(p_firm, m.user_id, 'money.view')
          when 'off_site_punch' then public.user_has_permission(p_firm, m.user_id, 'attendance.mark')
          when 'missed_punch_out' then public.user_has_permission(p_firm, m.user_id, 'attendance.correct')
          when 'low_stock' then public.user_has_permission(p_firm, m.user_id, 'stock.adjust')
          when 'overdue_snag' then public.user_has_permission(p_firm, m.user_id, 'approvals.approve')
        end
$$;

-- Inserts one notification unless (user, key) exists or the user switched the category off in the app.
-- Queues an email when the user's preference says so. Returns true when it inserted. Internal.
create or replace function public.notify(p_firm uuid, p_user uuid, p_kind public.alert_kind, p_title text, p_body text,
                                         p_link text, p_project uuid, p_dedupe text)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
  v_pref public.notification_prefs;
  v_id uuid;
  v_email text;
  v_url text;
begin
  if p_user is null or p_dedupe is null then
    return false;
  end if;
  select * into v_pref from public.notification_prefs where user_id = p_user and firm_id = p_firm and kind = p_kind;
  if not coalesce(v_pref.in_app, true) then
    return false;
  end if;
  insert into public.notifications (firm_id, user_id, kind, title, body, link, project_id, dedupe_key)
  values (p_firm, p_user, p_kind, left(p_title, 200), p_body, p_link, p_project, p_dedupe)
  on conflict (user_id, dedupe_key) do nothing
  returning id into v_id;
  if v_id is null then
    return false;
  end if;
  if coalesce(v_pref.email, false) then
    select email into v_email from auth.users where id = p_user;
    if v_email is not null then
      select coalesce(value #>> '{}', '') into v_url from public.platform_settings where key = 'app_url';
      insert into public.email_outbox (firm_id, to_email, subject, html, notification_id)
      values (p_firm, v_email, left(p_title, 200),
              '<p><strong>' || public.html_escape(p_title) || '</strong></p>'
              || case when p_body is not null then '<p>' || public.html_escape(p_body) || '</p>' else '' end
              || case when p_link is not null then '<p><a href="' || public.html_escape(coalesce(v_url, '') || '/#' || p_link)
                                                   || '">Open in IPMAPP</a></p>' else '' end
              || '<p style="color:#888">You get this email because it is switched on in your notification settings.</p>',
              v_id);
    end if;
  end if;
  return true;
end;
$$;

create or replace function public.list_notifications(p_firm uuid, p_unread_only boolean)
returns setof public.notifications language sql stable security definer set search_path = ''
as $$
  select * from public.notifications
  where user_id = auth.uid() and firm_id = p_firm and (not coalesce(p_unread_only, false) or read_at is null)
  order by created_at desc limit 100
$$;

create or replace function public.unread_count(p_firm uuid)
returns int language sql stable security definer set search_path = ''
as $$ select count(*)::int from public.notifications where user_id = auth.uid() and firm_id = p_firm and read_at is null $$;

create or replace function public.mark_read(p_ids uuid[])
returns void language sql security definer set search_path = ''
as $$ update public.notifications set read_at = now() where user_id = auth.uid() and id = any (p_ids) and read_at is null $$;

create or replace function public.mark_all_read(p_firm uuid)
returns void language sql security definer set search_path = ''
as $$ update public.notifications set read_at = now() where user_id = auth.uid() and firm_id = p_firm and read_at is null $$;

create or replace function public.get_notification_prefs(p_firm uuid)
returns table (kind public.alert_kind, in_app boolean, email boolean)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  return query
  select k.kind, coalesce(p.in_app, true), coalesce(p.email, false)
  from unnest(enum_range(null::public.alert_kind)) as k(kind)
  left join public.notification_prefs p on p.user_id = auth.uid() and p.firm_id = p_firm and p.kind = k.kind
  order by k.kind;
end;
$$;

create or replace function public.set_notification_pref(p_firm uuid, p_kind public.alert_kind, p_in_app boolean, p_email boolean)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_firm_member(p_firm) then
    raise exception 'not_authorized';
  end if;
  if p_kind is null or p_in_app is null or p_email is null then
    raise exception 'invalid_input';
  end if;
  insert into public.notification_prefs (user_id, firm_id, kind, in_app, email) values (auth.uid(), p_firm, p_kind, p_in_app, p_email)
  on conflict (user_id, firm_id, kind) do update set in_app = excluded.in_app, email = excluded.email;
end;
$$;

grant execute on function public.list_notifications(uuid, boolean) to authenticated;
grant execute on function public.unread_count(uuid) to authenticated;
grant execute on function public.mark_read(uuid[]) to authenticated;
grant execute on function public.mark_all_read(uuid) to authenticated;
grant execute on function public.get_notification_prefs(uuid) to authenticated;
grant execute on function public.set_notification_pref(uuid, public.alert_kind, boolean, boolean) to authenticated;
