-- Role dashboards: one section per role held; money only with money permissions.
begin;
select plan(8);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('ac@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-10-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in'), tests.get_user_id('pm@x.in')]);
select tests.clear_authentication();
insert into public.workers (id, firm_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'Ramesh', 'daily', 70000);
insert into public.work_plans (firm_id, date, project_id, worker_id) values
  (current_setting('t.f')::uuid, public.ist_date(now()), current_setting('t.p')::uuid, '00000000-0000-0000-0000-0000000000a1');
insert into public.issues (firm_id, project_id, title) values (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Water leak');
insert into public.material_requests (firm_id, number, project_id, status, submitted_at) values
  (current_setting('t.f')::uuid, 4, current_setting('t.p')::uuid, 'pending_approval', now() - interval '3 days'),
  (current_setting('t.f')::uuid, 5, current_setting('t.p')::uuid, 'pending_approval', now() - interval '1 day');
insert into public.vendors (id, firm_id, name) values ('00000000-0000-0000-0000-0000000000f1', current_setting('t.f')::uuid, 'Shree Traders');
insert into public.payments (firm_id, party, vendor_id, kind, status, amount_paise, paid_on, mode) values
  (current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1', 'vendor_advance', 'pending_verification', 100000, current_date, 'upi');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is((select array_agg(k order by k) from jsonb_object_keys(public.dashboard(current_setting('t.f')::uuid)) k),
  array['accounts','owner','pm','site'], 'admin sees all four sections');
select is((select array_agg(w ->> 'number') from jsonb_array_elements(public.dashboard(current_setting('t.f')::uuid) -> 'owner' -> 'waiting_2d') w),
  array['4'], 'only the request waiting more than 2 days');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select array_agg(k) from jsonb_object_keys(public.dashboard(current_setting('t.f')::uuid)) k), array['site'], 'site engineer: site only');
select is(public.dashboard(current_setting('t.f')::uuid) -> 'site' -> 'today_plan' -> 0 ->> 'name', 'Ramesh', 'today''s plan');
select is(jsonb_array_length(public.dashboard(current_setting('t.f')::uuid) -> 'site' -> 'open_issues'), 1, 'open issues');

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select ok((public.dashboard(current_setting('t.f')::uuid) -> 'pm' -> 'slipping' -> 0 ->> 'days_late')::int > 0, 'slipping activities with days late');
select ok(not (public.dashboard(current_setting('t.f')::uuid) ? 'owner'), 'a PM gets no owner section');

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is((public.dashboard(current_setting('t.f')::uuid) -> 'accounts' -> 'unverified' ->> 'vendor')::int, 1, 'unverified vendor payment');

select * from finish();
rollback;
