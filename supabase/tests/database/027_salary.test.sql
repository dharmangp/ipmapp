-- Monthly salary sheets: gross, approved OT, advance recovery (never a negative net), regeneration while draft,
-- approval locks the month, and paying creates salary payments.
begin;
select plan(9);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select set_config('t.w5', public.upsert_worker(current_setting('t.f')::uuid,
  '{"name":"Ramesh","daily_wage_paise":70000,"ot_rate_paise":10000,"max_advance_paise":200000}')::text, true);
select set_config('t.w6', public.upsert_worker(current_setting('t.f')::uuid,
  '{"name":"Mohan","daily_wage_paise":60000,"max_advance_paise":1000000}')::text, true);

select tests.clear_authentication();
insert into public.payments (firm_id, party, worker_id, kind, status, amount_paise, paid_on, mode) values
  (current_setting('t.f')::uuid, 'worker', current_setting('t.w5')::uuid, 'advance', 'confirmed', 165000, '2026-10-31', 'cash'),
  (current_setting('t.f')::uuid, 'worker', current_setting('t.w6')::uuid, 'advance', 'confirmed', 500000, '2026-10-31', 'cash');
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type, ot_hours, ot_approved) values
  (current_setting('t.f')::uuid, current_setting('t.w5')::uuid, current_setting('t.p')::uuid, '2026-11-02', 'present', 0, false),
  (current_setting('t.f')::uuid, current_setting('t.w5')::uuid, current_setting('t.p')::uuid, '2026-11-03', 'half', 0, false),
  (current_setting('t.f')::uuid, current_setting('t.w5')::uuid, current_setting('t.p')::uuid, '2026-11-04', 'present_1_5', 0, false),
  (current_setting('t.f')::uuid, current_setting('t.w5')::uuid, current_setting('t.p')::uuid, '2026-11-05', 'present_ot', 2, true),
  (current_setting('t.f')::uuid, current_setting('t.w5')::uuid, current_setting('t.p')::uuid, '2026-11-06', 'missed_punch_out', 0, false),
  (current_setting('t.f')::uuid, current_setting('t.w6')::uuid, current_setting('t.p')::uuid, '2026-11-02', 'present', 0, false);

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.s', public.generate_salary_sheet(current_setting('t.f')::uuid, '2026-11-01')::text, true);
select is((select gross_paise + ot_paise || ':' || advance_recovered_paise || ':' || net_paise from public.salary_sheet_lines
           where sheet_id = current_setting('t.s')::uuid and worker_id = current_setting('t.w5')::uuid),
  '335000:165000:170000', 'gross ₹3,350, last month''s ₹1,650 advance recovered, net ₹1,700');
-- Review Focus #4: an advance larger than the month's pay
select is((select advance_recovered_paise || ':' || net_paise from public.salary_sheet_lines
           where sheet_id = current_setting('t.s')::uuid and worker_id = current_setting('t.w6')::uuid),
  '60000:0', 'recovers only what was earned; net never negative');
select is(public.generate_salary_sheet(current_setting('t.f')::uuid, '2026-11-01')::text, current_setting('t.s'), 'regenerating a draft keeps the sheet');
select is((select sum(net_paise) from public.salary_sheet_lines where sheet_id = current_setting('t.s')::uuid), 170000::numeric, 'same totals');
select is(jsonb_array_length(public.get_salary_sheet(current_setting('t.s')::uuid) -> 'lines'), 2, 'sheet has two lines');

select public.approve_salary_sheet(current_setting('t.s')::uuid);
select throws_ok(format($$ select public.generate_salary_sheet(%L, '2026-11-01') $$, current_setting('t.f')),
  'P0001', 'invalid_state', 'an approved sheet is not regenerated');
select throws_ok(format($$ select public.correct_attendance(%L, null, '2026-11-15', 'present', 'Late entry') $$, current_setting('t.w5')),
  'P0001', 'period_settled', 'the approved month is locked');

select public.mark_salary_paid(current_setting('t.s')::uuid, '2026-12-01', 'bank');
select is((select count(*)::int from public.payments where salary_sheet_id = current_setting('t.s')::uuid and kind = 'salary'
           and status = 'pending_verification'), 1, 'one salary payment (lines with net > 0)');
select is((select status::text from public.salary_sheets where id = current_setting('t.s')::uuid), 'paid', 'sheet paid');

select * from finish();
rollback;
