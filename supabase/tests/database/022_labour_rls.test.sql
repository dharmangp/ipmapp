-- Labour visibility: people, punches, days, payments and selfies. A worker sees themself, a contractor their
-- gang, core members the people at projects they can see, payroll/labour managers everyone.
begin;
select plan(17);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('se1@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('lab@x.in');
select tests.create_user('con@x.in');
select tests.create_user('b@g.in');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select public.create_firm('Firm G', null);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se1@x.in','se2@x.in']) e;
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select public.invite_member(current_setting('t.f')::uuid, 'con@x.in', null, '{contractor}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('se1@x.in'), tests.get_user_id('lab@x.in'), tests.get_user_id('con@x.in')]);

select tests.clear_authentication();
insert into public.contractors (id, firm_id, user_id, name) values
  ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, tests.get_user_id('con@x.in'), 'Ganesh Contractor');
insert into public.workers (id, firm_id, user_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, tests.get_user_id('lab@x.in'), 'Ramesh', 'daily', 70000);
insert into public.workers (id, firm_id, contractor_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a2', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000c1', 'Suresh', 'daily', 60000);
insert into public.punches (id, firm_id, worker_id, project_id, kind, at, photo_paths, created_by) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, 'in', now(), '{x}', tests.get_user_id('lab@x.in')),
  ('00000000-0000-0000-0000-0000000000b2', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a2', current_setting('t.p')::uuid, 'in', now(), '{x}', tests.get_user_id('con@x.in'));
insert into public.punches (id, firm_id, contractor_id, project_id, kind, at, photo_paths, headcount, created_by) values
  ('00000000-0000-0000-0000-0000000000b3', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000c1', current_setting('t.p')::uuid, 'in', now(), '{x}', 8, tests.get_user_id('con@x.in'));
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type, ot_hours) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, current_date, 'present_ot', 2);
insert into public.payments (firm_id, party, worker_id, kind, status, amount_paise, created_by) values
  (current_setting('t.f')::uuid, 'worker', '00000000-0000-0000-0000-0000000000a1', 'advance', 'pending', 50000, tests.get_user_id('adm@x.in'));
insert into storage.objects (bucket_id, name) values
  ('project-files', current_setting('t.f') || '/attendance/00000000-0000-0000-0000-0000000000b1/a.jpg'),
  ('project-files', current_setting('t.f') || '/attendance/00000000-0000-0000-0000-0000000000b2/b.jpg');

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is((select count(*)::int from public.workers) + (select count(*)::int from public.contractors), 3, 'accountant sees all three people');
select is((select count(*)::int from public.punches), 3, 'accountant sees all punches');
select is((select count(*)::int from public.payments), 1, 'accountant sees the payment');

select tests.authenticate_as(tests.get_user_id('se1@x.in'));
select is((select count(*)::int from public.punches), 3, 'SE1 sees punches at P1');
select is((select count(*)::int from public.payments), 0, 'SE1 sees no payments');

-- Review Focus #5
select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select is((select count(*)::int from public.punches), 0, 'SE2 (not on P1) sees no punches');
select is((select count(*)::int from storage.objects where name like current_setting('t.f') || '/attendance/%'), 0, 'SE2 sees no selfies');

select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select is((select array_agg(distinct worker_id::text) from public.punches), array['00000000-0000-0000-0000-0000000000a1'], 'labour sees only their own punches');
select is((select count(*)::int from public.attendance_days), 1, 'labour sees their own day');
select is((select count(*)::int from public.payments), 1, 'labour sees their own payment');
select is(public.my_worker_id(current_setting('t.f')::uuid)::text, '00000000-0000-0000-0000-0000000000a1', 'my_worker_id');
select is((select count(*)::int from storage.objects where name like current_setting('t.f') || '/attendance/00000000-0000-0000-0000-0000000000b2/%'), 0, 'labour cannot read another selfie');
select is((select count(*)::int from storage.objects where name like current_setting('t.f') || '/attendance/00000000-0000-0000-0000-0000000000b1/%'), 1, 'labour reads their own selfie');

select tests.authenticate_as(tests.get_user_id('con@x.in'));
select is((select array_agg(id::text) from public.workers), array['00000000-0000-0000-0000-0000000000a2'], 'contractor sees only their gang worker');
select is((select count(*)::int from public.punches), 2, 'contractor sees their own and their gang''s punches');

select tests.authenticate_as(tests.get_user_id('b@g.in'));
select is((select count(*)::int from public.workers) + (select count(*)::int from public.contractors) + (select count(*)::int from public.punches)
        + (select count(*)::int from public.attendance_days) + (select count(*)::int from public.payments), 0, 'another firm sees nothing');
select is((select count(*)::int from storage.objects where name like current_setting('t.f') || '/%'), 0, 'another firm reads no files');

select * from finish();
rollback;
