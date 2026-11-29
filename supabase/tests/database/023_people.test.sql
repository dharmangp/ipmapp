-- Workers and contractors (login optional), pay masking, holidays, the caller's own labour profile.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('se@x.in');
select tests.create_user('lab@x.in');
select tests.create_user('out@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in'), tests.get_user_id('lab@x.in')]);

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.w', public.upsert_worker(current_setting('t.f')::uuid, jsonb_build_object(
  'name', 'Ramesh', 'trade', 'Carpenter', 'pay_type', 'daily', 'daily_wage_paise', 70000, 'ot_rate_paise', 10000,
  'user_id', tests.get_user_id('lab@x.in')))::text, true);
select isnt(nullif(current_setting('t.w'), ''), null, 'accountant adds a daily worker');
select throws_ok(format($$ select public.upsert_worker(%L, '{"name":"Monthly Man","pay_type":"monthly"}') $$, current_setting('t.f')),
  'P0001', 'invalid_input', 'monthly worker needs a salary');
select throws_ok(format($$ select public.upsert_worker(%L, jsonb_build_object('name','Twin','daily_wage_paise',1,'user_id',%L)) $$,
  current_setting('t.f'), tests.get_user_id('lab@x.in')), 'P0001', 'invalid_input', 'one login links to one worker');
select throws_ok(format($$ select public.upsert_worker(%L, jsonb_build_object('name','Stranger','daily_wage_paise',1,'user_id',%L)) $$,
  current_setting('t.f'), tests.get_user_id('out@x.in')), 'P0001', 'invalid_input', 'linked login must be a member');
select set_config('t.k', public.upsert_contractor(current_setting('t.f')::uuid, '{"name":"Ganesh Contractor","trade":"POP"}')::text, true);
select is((select count(*)::int from public.list_people(current_setting('t.f')::uuid)), 2, 'list_people shows both');
select is((public.get_worker(current_setting('t.w')::uuid) ->> 'daily_wage_paise')::bigint, 70000::bigint, 'accountant sees the wage');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.set_holiday(current_setting('t.f')::uuid, '2026-12-25', 'Christmas');
select is((select name from public.firm_holidays where date = '2026-12-25'), 'Christmas', 'holiday saved');
select public.set_holiday(current_setting('t.f')::uuid, '2026-12-25', null);
select is((select count(*)::int from public.firm_holidays), 0, 'null name removes it');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.upsert_worker(%L, '{"name":"X Y","daily_wage_paise":1}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'site engineer cannot add workers');
select is(public.get_worker(current_setting('t.w')::uuid) ->> 'daily_wage_paise', null, 'site engineer does not see the wage');
select is(public.get_worker(current_setting('t.w')::uuid) ->> 'name', 'Ramesh', 'but sees the worker');
select throws_ok(format($$ select public.set_holiday(%L, '2026-12-25', 'Christmas') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'only payroll sets holidays');

select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select is(public.my_labour_profile(current_setting('t.f')::uuid) ->> 'worker_id', current_setting('t.w'), 'my_labour_profile finds the linked worker');

select * from finish();
rollback;
