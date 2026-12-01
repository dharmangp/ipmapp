-- Earnings from day types, advances and their limit, contractor requests through to confirmed, chowk labour,
-- settlements that lock a period, and admin-only write-offs.
begin;
select plan(16);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('lab@x.in');
select tests.create_user('con@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select public.invite_member(current_setting('t.f')::uuid, 'con@x.in', null, '{contractor}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('pm@x.in'), tests.get_user_id('lab@x.in'), tests.get_user_id('con@x.in')]);
select set_config('t.w1', public.upsert_worker(current_setting('t.f')::uuid, jsonb_build_object('name', 'Ramesh',
  'daily_wage_paise', 70000, 'ot_rate_paise', 10000, 'max_advance_paise', 200000, 'user_id', tests.get_user_id('lab@x.in')))::text, true);
select set_config('t.w2', public.upsert_worker(current_setting('t.f')::uuid,
  '{"name":"Sunita","pay_type":"monthly","monthly_salary_paise":3000000,"weekly_off":[0],"joined_on":"2026-11-01"}')::text, true);
select set_config('t.k1', public.upsert_contractor(current_setting('t.f')::uuid,
  jsonb_build_object('name', 'Ganesh', 'user_id', tests.get_user_id('con@x.in')))::text, true);

select tests.clear_authentication();
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type, ot_hours) values
  (current_setting('t.f')::uuid, current_setting('t.w1')::uuid, current_setting('t.p')::uuid, '2026-11-02', 'present', 0),
  (current_setting('t.f')::uuid, current_setting('t.w1')::uuid, current_setting('t.p')::uuid, '2026-11-03', 'half', 0),
  (current_setting('t.f')::uuid, current_setting('t.w1')::uuid, current_setting('t.p')::uuid, '2026-11-04', 'present_1_5', 0),
  (current_setting('t.f')::uuid, current_setting('t.w1')::uuid, current_setting('t.p')::uuid, '2026-11-05', 'present_ot', 2),
  (current_setting('t.f')::uuid, current_setting('t.w1')::uuid, current_setting('t.p')::uuid, '2026-11-06', 'missed_punch_out', 0);
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type)
select current_setting('t.f')::uuid, current_setting('t.w2')::uuid, current_setting('t.p')::uuid, d::date, 'present'
from generate_series('2026-11-01'::date, '2026-11-30'::date, interval '1 day') d where extract(dow from d) <> 0;

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is(public.worker_earnings(current_setting('t.w1')::uuid, '2026-11-01', '2026-11-30'), 315000::bigint, '700+350+1050+700+350, OT not yet approved');
select tests.clear_authentication();
update public.attendance_days set ot_approved = true where worker_id = current_setting('t.w1')::uuid and date = '2026-11-05';
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is(public.worker_earnings(current_setting('t.w1')::uuid, '2026-11-01', '2026-11-30'), 335000::bigint, 'approved OT adds 2 h × ₹100');
select is(public.worker_earnings(current_setting('t.w2')::uuid, '2026-11-01', '2026-11-30'), 3000000::bigint, 'monthly: 25 days + 5 Sundays');

-- Review Focus #4: advances and the limit
select lives_ok(format($$ select public.record_payment(%L, jsonb_build_object('party','worker','worker_id',%L,'kind','advance',
  'amount_paise',500000,'paid_on','2026-11-20','mode','upi')) $$, current_setting('t.f'), current_setting('t.w1')), 'advance within the limit');
select throws_ok(format($$ select public.record_payment(%L, jsonb_build_object('party','worker','worker_id',%L,'kind','advance',
  'amount_paise',50000,'paid_on','2026-11-21','mode','cash')) $$, current_setting('t.f'), current_setting('t.w1')),
  'P0001', 'advance_limit', 'over the advance limit');
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select is((public.my_attendance(current_setting('t.f')::uuid, '2026-11-01') ->> 'advance_paise')::bigint, 165000::bigint, 'worker sees their advance');
select is((select count(*)::int from jsonb_array_elements(public.my_attendance(current_setting('t.f')::uuid, '2026-11-01') -> 'days') d
           where d ? 'ot_hours'), 0, 'and no overtime');

-- Contractor request: requested → pending → pending_verification → confirmed (by someone else)
select tests.authenticate_as(tests.get_user_id('con@x.in'));
select set_config('t.cr', public.create_contractor_request(current_setting('t.f')::uuid, current_setting('t.p')::uuid, 5000000,
  'contract', 'running', 'POP ceiling, first bill')::text, true);
select is((select status::text from public.payments where id = current_setting('t.cr')::uuid), 'requested', 'contractor requested');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.decide_contractor_request(current_setting('t.cr')::uuid, true, null);
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select public.mark_payment_paid(current_setting('t.cr')::uuid, '2026-11-25', 'upi', 'UTR123');
select is((select status::text from public.payments where id = current_setting('t.cr')::uuid), 'pending_verification', 'marked paid');
select throws_ok(format($$ select public.confirm_payment(%L) $$, current_setting('t.cr')), 'P0001', 'not_authorized', 'not by the same person');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.confirm_payment(current_setting('t.cr')::uuid);
select is((select status::text from public.payments where id = current_setting('t.cr')::uuid), 'confirmed', 'admin confirmed');

-- Chowk labour
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.ch', public.add_chowk_entry(current_setting('t.p')::uuid, '2026-11-10', 'Mason', 3, 90000, 2)::text, true);
select is((select amount_paise::text || ':' || status::text from public.payments where chowk_entry_id = current_setting('t.ch')::uuid),
  '540000:pending', '3 × ₹900 × 2 days becomes a pending payment');

-- Review Focus #3: settlement locks the period
select public.settle_party(current_setting('t.w1')::uuid, null, '2026-11-10', false, null);
select throws_ok(format($$ select public.record_payment(%L, jsonb_build_object('party','worker','worker_id',%L,'kind','wage',
  'amount_paise',1000,'paid_on','2026-11-09','mode','cash')) $$, current_setting('t.f'), current_setting('t.w1')),
  'P0001', 'period_settled', 'no payment inside a settled period');
select throws_ok(format($$ select public.settle_party(null, %L, '2026-11-30', true, 'Closed') $$, current_setting('t.k1')),
  'P0001', 'not_authorized', 'only an admin writes off');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.settle_party(null, %L, '2026-11-30', true, ' ') $$, current_setting('t.k1')),
  'P0001', 'invalid_input', 'a write-off needs a reason');
select public.settle_party(null, current_setting('t.k1')::uuid, '2026-11-30', true, 'Closed with discount');
select is((select balance_paise::text || ':' || written_off from public.labour_settlements where contractor_id = current_setting('t.k1')::uuid),
  '0:true', 'written off to zero');

select * from finish();
rollback;
