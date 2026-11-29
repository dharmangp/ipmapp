-- Attendance corrections (office roles, reason, Absent→Present flag, admin clears), OT approval, settled
-- periods locked, the site board and the worker's own month.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('lab@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se@x.in','se2@x.in']) e;
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in'), tests.get_user_id('lab@x.in')]);
select set_config('t.w', public.upsert_worker(current_setting('t.f')::uuid,
  jsonb_build_object('name', 'Ramesh', 'daily_wage_paise', 70000, 'user_id', tests.get_user_id('lab@x.in')))::text, true);
select tests.clear_authentication();
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type)
values (current_setting('t.f')::uuid, current_setting('t.w')::uuid, current_setting('t.p')::uuid, '2026-11-10', 'absent');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.correct_attendance(current_setting('t.w')::uuid, null, '2026-11-10', 'present', 'Forgot to punch');
select is((select flagged::text || ':' || flag_reason || ':' || set_by_office from public.attendance_days where date = '2026-11-10'),
  'true:absent_to_present:true', 'absent → present is flagged');
select throws_ok(format($$ select public.correct_attendance(%L, null, '2026-11-11', 'half', '  ') $$, current_setting('t.w')),
  'P0001', 'invalid_input', 'a reason is required');
select set_config('t.d', (select id::text from public.attendance_days where date = '2026-11-10'), true);
select throws_ok(format($$ select public.clear_attendance_flag(%L) $$, current_setting('t.d')), 'P0001', 'not_authorized', 'only an admin clears a flag');
select public.correct_attendance(current_setting('t.w')::uuid, null, '2026-11-12', 'present_ot', 'Stayed late', 2, current_setting('t.p')::uuid);
select set_config('t.ot', (select id::text from public.attendance_days where date = '2026-11-12'), true);
select is((select flagged from public.attendance_days where id = current_setting('t.ot')::uuid), true, 'no row → present is flagged too');
select public.approve_ot(current_setting('t.ot')::uuid, true);
select is((select ot_approved from public.attendance_days where id = current_setting('t.ot')::uuid), true, 'OT approved');
select is((select (r -> 'day' ->> 'ot_hours')::numeric from public.attendance_board(current_setting('t.p')::uuid, '2026-11-12') r), 2.0,
  'the board shows OT to the office');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.clear_attendance_flag(current_setting('t.d')::uuid);
select is((select flagged from public.attendance_days where id = current_setting('t.d')::uuid), false, 'admin cleared the flag');

-- Review Focus #3: settled periods are locked
select tests.clear_authentication();
insert into public.labour_settlements (firm_id, worker_id, up_to) values (current_setting('t.f')::uuid, current_setting('t.w')::uuid, '2026-11-05');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.correct_attendance(%L, null, '2026-11-03', 'present', 'Late entry') $$, current_setting('t.w')),
  'P0001', 'period_settled', 'a settled date cannot be corrected');

-- Review Focus #5
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select throws_ok(format($$ select public.correct_attendance(%L, null, '2026-11-13', 'present', 'me') $$, current_setting('t.w')),
  'P0001', 'not_authorized', 'a worker cannot correct their own day');
select is(jsonb_array_length(public.my_attendance(current_setting('t.f')::uuid, '2026-11-01') -> 'days'), 2, 'worker sees their month');
select is((select count(*)::int from jsonb_array_elements(public.my_attendance(current_setting('t.f')::uuid, '2026-11-01') -> 'days') d
           where d ? 'ot_hours'), 0, 'without overtime');
select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select throws_ok(format($$ select public.attendance_board(%L, '2026-11-12') $$, current_setting('t.p')),
  'P0001', 'not_authorized', 'a site engineer not on the project sees no board');
select throws_ok(format($$ select public.approve_ot(%L, true) $$, current_setting('t.ot')), 'P0001', 'not_authorized', 'nor approves its OT');

select * from finish();
rollback;
