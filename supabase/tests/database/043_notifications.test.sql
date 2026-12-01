-- Notification inbox: de-duplicated inserts, preferences (in-app / email), the email queue, recipients by
-- permission and project visibility, own-rows-only reads and writes.
begin;
select plan(11);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('se2@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se@x.in','se2@x.in']) e;
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);

select tests.clear_authentication();
select ok(public.notify(current_setting('t.f')::uuid, tests.get_user_id('adm@x.in'), 'low_stock', 'Cement low', 'Sharma 20 bag', '/materials', null, 'k1'),
  'first notify inserts');
select ok(not public.notify(current_setting('t.f')::uuid, tests.get_user_id('adm@x.in'), 'low_stock', 'Cement low', 'Sharma 20 bag', '/materials', null, 'k1'),
  'the same key again does nothing');
select is((select count(*)::int from public.alert_recipients(current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'off_site_punch') r
           where r = tests.get_user_id('adm@x.in') or r = tests.get_user_id('se@x.in')), 2, 'admin and the project''s site engineer are recipients');
select ok(not exists (select 1 from public.alert_recipients(current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'off_site_punch') r
                      where r = tests.get_user_id('se2@x.in')), 'a site engineer off the project is not');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is(public.unread_count(current_setting('t.f')::uuid), 1, 'one unread');
select public.mark_all_read(current_setting('t.f')::uuid);
select is(public.unread_count(current_setting('t.f')::uuid), 0, 'all read');
select is((select count(*)::int from public.get_notification_prefs(current_setting('t.f')::uuid)), cardinality(enum_range(null::public.alert_kind)), 'every category');
select public.set_notification_pref(current_setting('t.f')::uuid, 'low_stock', true, true);
select public.set_notification_pref(current_setting('t.f')::uuid, 'budget_crossed', false, false);

select tests.clear_authentication();
select public.notify(current_setting('t.f')::uuid, tests.get_user_id('adm@x.in'), 'low_stock', 'Sand low', null, '/materials', null, 'k2');
select is((select to_email || ' ' || status from public.email_outbox where firm_id = current_setting('t.f')::uuid), 'adm@x.in queued', 'email on: one email queued');
select ok(not public.notify(current_setting('t.f')::uuid, tests.get_user_id('adm@x.in'), 'budget_crossed', 'Over', null, '/', null, 'k3'),
  'in-app off: nothing inserted');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.mark_read(array(select id from public.notifications));
select tests.clear_authentication();
select is((select count(*)::int from public.notifications where user_id = tests.get_user_id('adm@x.in') and read_at is null), 1,
  'someone else cannot mark my notifications read');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.list_notifications(current_setting('t.f')::uuid, false)), 0, 'the site engineer lists none of mine');

select * from finish();
rollback;
