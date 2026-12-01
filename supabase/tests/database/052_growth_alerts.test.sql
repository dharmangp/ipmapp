-- Growth reminders: lead follow-ups to the owner once per follow-up date; overdue approvals to designers and admins,
-- with a reminder to the client, once per revision; the overdue list for Home.
begin;
select plan(9);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('dev@x.in');
select tests.create_user('cleo@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'dev@x.in', null, '{designer}');
select public.invite_member(current_setting('t.f')::uuid, 'cleo@x.in', null, '{client}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('se@x.in'), tests.get_user_id('dev@x.in'), tests.get_user_id('cleo@x.in')]);
select tests.clear_authentication();
select set_config('t.today', public.ist_date(now())::text, true);

insert into public.leads (id, firm_id, name, phone, owner_id, next_follow_up, follow_up_note) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, 'Mrs Kapoor', '+919820012345', tests.get_user_id('pm@x.in'),
   current_setting('t.today')::date, 'Send the quote');
insert into public.approval_items (id, firm_id, project_id, title, category, status, revision, due_date, created_by) values
  ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Kitchen laminate', 'laminate',
   'pending', 1, current_setting('t.today')::date - 1, tests.get_user_id('dev@x.in'));

select public.raise_growth_alerts();
select public.raise_growth_alerts();
select is((select count(*)::int from public.notifications where kind = 'lead_follow_up' and user_id = tests.get_user_id('pm@x.in')), 1,
  'follow-up to the owner once');
select is((select count(*)::int from public.notifications where kind = 'lead_follow_up' and user_id = tests.get_user_id('se@x.in')), 0,
  'nobody else');
update public.leads set next_follow_up = current_setting('t.today')::date + 1 where id = '00000000-0000-0000-0000-0000000000b1';
select public.raise_growth_alerts();
update public.leads set next_follow_up = current_setting('t.today')::date - 1 where id = '00000000-0000-0000-0000-0000000000b1';
select public.raise_growth_alerts();
select is((select count(*)::int from public.notifications where kind = 'lead_follow_up' and user_id = tests.get_user_id('pm@x.in')), 2,
  'a new follow-up date raises a new reminder');

select is((select count(*)::int from public.notifications where kind = 'approval_overdue'
           and user_id in (tests.get_user_id('dev@x.in'), tests.get_user_id('adm@x.in'))), 2, 'overdue: designer and admin once each');
select is((select count(*)::int from public.notifications where kind = 'approval_overdue' and user_id = tests.get_user_id('se@x.in')), 0,
  'not the site engineer');
select is((select count(*)::int from public.notifications where kind = 'approval_pending' and user_id = tests.get_user_id('cleo@x.in')), 1,
  'the client is reminded once');

select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select is((select (r ->> 'days_overdue')::int from public.overdue_approvals(current_setting('t.f')::uuid) r), 1, 'overdue list for Home');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.overdue_approvals(%L) $$, current_setting('t.f')), 'P0001', 'not_authorized',
  'site engineer has no overdue list');
select is((select count(*)::int from public.get_notification_prefs(current_setting('t.f')::uuid)), 8, 'eight categories');

select * from finish();
rollback;
