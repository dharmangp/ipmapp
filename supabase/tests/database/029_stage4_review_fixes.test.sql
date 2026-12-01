-- Stage 4 review fixes: salary over consecutive months with allowances, mid-month joiners, contractor
-- advances, voiding payments, wage columns hidden, real photos required, crew marking locks, phone-less workers.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('se@x.in');
select tests.create_user('lab@x.in');
select tests.create_user('con@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select public.invite_member(current_setting('t.f')::uuid, 'con@x.in', null, '{contractor}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('se@x.in'), tests.get_user_id('lab@x.in'), tests.get_user_id('con@x.in')]);
select set_config('t.m', public.upsert_worker(current_setting('t.f')::uuid,
  '{"name":"Sunita","pay_type":"monthly","monthly_salary_paise":3000000,"allowances_paise":200000,"weekly_off":[0],"joined_on":"2026-11-01"}')::text, true);
select set_config('t.j', public.upsert_worker(current_setting('t.f')::uuid,
  '{"name":"Late Joiner","pay_type":"monthly","monthly_salary_paise":3000000,"weekly_off":[0],"joined_on":"2026-11-20"}')::text, true);
select set_config('t.nophone', public.upsert_worker(current_setting('t.f')::uuid, '{"name":"Mason No Phone","daily_wage_paise":60000}')::text, true);
select set_config('t.w', public.upsert_worker(current_setting('t.f')::uuid,
  jsonb_build_object('name', 'Ramesh', 'daily_wage_paise', 70000, 'max_advance_paise', 10000000, 'user_id', tests.get_user_id('lab@x.in')))::text, true);
select set_config('t.k', public.upsert_contractor(current_setting('t.f')::uuid,
  jsonb_build_object('name', 'Ganesh', 'user_id', tests.get_user_id('con@x.in')))::text, true);
select tests.clear_authentication();
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type)
select current_setting('t.f')::uuid, current_setting('t.m')::uuid, current_setting('t.p')::uuid, d::date, 'present'
from generate_series('2026-11-01'::date, '2026-12-31'::date, interval '1 day') d where extract(dow from d) <> 0;

-- I10: a monthly worker who joined on the 20th is paid only from the 20th (Sundays 22 and 29)
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is(public.worker_earnings(current_setting('t.j')::uuid, '2026-11-01', '2026-11-30'), 200000::bigint, 'no pay before joining');

-- C3 + C4: November paid on 3 Dec with a ₹2,000 allowance; December is not cut
select set_config('t.nov', public.generate_salary_sheet(current_setting('t.f')::uuid, '2026-11-01')::text, true);
select is((select net_paise from public.salary_sheet_lines where sheet_id = current_setting('t.nov')::uuid and worker_id = current_setting('t.m')::uuid),
  3200000::bigint, 'November net is salary + allowance');
select public.approve_salary_sheet(current_setting('t.nov')::uuid);
select public.mark_salary_paid(current_setting('t.nov')::uuid, '2026-12-03', 'bank');
select set_config('t.dec', public.generate_salary_sheet(current_setting('t.f')::uuid, '2026-12-01')::text, true);
select is((select net_paise || ':' || advance_recovered_paise from public.salary_sheet_lines
           where sheet_id = current_setting('t.dec')::uuid and worker_id = current_setting('t.m')::uuid),
  '3200000:0', 'December is paid in full: last month''s salary and allowance are not taken back');

-- I5: a contractor advance shows as an advance
select public.record_payment(current_setting('t.f')::uuid, jsonb_build_object('party', 'contractor', 'contractor_id', current_setting('t.k'),
  'kind', 'advance', 'amount_paise', 1000000, 'paid_on', '2026-11-25', 'mode', 'cash'));
select is((select advance from public.person_balance(null, current_setting('t.k')::uuid)), 1000000::bigint, 'contractor advance is visible');

-- I6: a mistaken payment can be voided, but not by the person who marked it paid
select set_config('t.pay', public.record_payment(current_setting('t.f')::uuid, jsonb_build_object('party', 'worker', 'worker_id', current_setting('t.w'),
  'kind', 'wage', 'amount_paise', 5000000, 'paid_on', '2026-11-26', 'mode', 'cash'))::text, true);
select throws_ok(format($$ select public.reject_payment(%L, 'Typo') $$, current_setting('t.pay')), 'P0001', 'not_authorized', 'not by the same person');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.reject_payment(%L, ' ') $$, current_setting('t.pay')), 'P0001', 'invalid_input', 'a reason is required');
select public.reject_payment(current_setting('t.pay')::uuid, 'Typo: was ₹5,000');
select is((select status::text from public.payments where id = current_setting('t.pay')::uuid), 'rejected', 'voided');

-- I2: wages are not readable from the table
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok($$ select daily_wage_paise from public.workers $$, '42501', null, 'wage columns are not selectable');
select is((select count(*)::int from public.workers where name = 'Ramesh'), 1, 'other columns still are');

-- I7: a site engineer who marks attendance sees phone-less workers
select is((select count(*)::int from public.list_people(current_setting('t.f')::uuid) x where x ->> 'id' = current_setting('t.nophone')), 1,
  'phone-less worker visible for crew marking');

-- I4: crew marking respects locks and dates
select tests.clear_authentication();
insert into public.labour_settlements (firm_id, worker_id, up_to) values
  (current_setting('t.f')::uuid, current_setting('t.nophone')::uuid, (now() at time zone 'Asia/Kolkata')::date);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.mark_crew_attendance(%L, array[%L]::uuid[], (now() at time zone 'Asia/Kolkata')::date, 'present', %L, null, null) $$,
  current_setting('t.p'), current_setting('t.nophone'), current_setting('t.f') || '/attendance/00000000-0000-0000-0000-000000000099/g.jpg'),
  'P0001', 'period_settled', 'cannot mark into a settled day');
select throws_ok(format($$ select public.mark_crew_attendance(%L, array[%L]::uuid[], (now() at time zone 'Asia/Kolkata')::date - 30, 'present', %L, null, null) $$,
  current_setting('t.p'), current_setting('t.w'), current_setting('t.f') || '/attendance/00000000-0000-0000-0000-000000000099/g.jpg'),
  'P0001', 'invalid_input', 'only the last 7 days');

-- I3: a punch needs real photos under its own folder
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select throws_ok(format($$ select public.record_punch(%L) $$, jsonb_build_object('id', gen_random_uuid(), 'firm_id', current_setting('t.f'),
  'project_id', current_setting('t.p'), 'kind', 'in', 'at', now(), 'photo_paths', '["x"]'::jsonb)), 'P0001', 'invalid_input', 'no real selfie');

select * from finish();
rollback;
