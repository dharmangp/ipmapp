-- Punches: geofence flags, idempotent sync, order and clock checks, photos, contractor headcount, crew marking,
-- office-set days, missed punch-outs and the grace period.
begin;
select plan(22);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('lab@x.in');
select tests.create_user('con@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select public.invite_member(current_setting('t.f')::uuid, 'con@x.in', null, '{contractor}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  '{"start_date":"2026-12-01","lat":19.1,"lng":72.85}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('se@x.in'), tests.get_user_id('lab@x.in'), tests.get_user_id('con@x.in')]);
select set_config('t.w1', public.upsert_worker(current_setting('t.f')::uuid,
  jsonb_build_object('name', 'Ramesh', 'daily_wage_paise', 70000, 'user_id', tests.get_user_id('lab@x.in')))::text, true);
select set_config('t.w3', public.upsert_worker(current_setting('t.f')::uuid, '{"name":"Mohan","daily_wage_paise":60000}')::text, true);
select set_config('t.w4', public.upsert_worker(current_setting('t.f')::uuid, '{"name":"Sohan","daily_wage_paise":60000}')::text, true);
select set_config('t.w5', public.upsert_worker(current_setting('t.f')::uuid, '{"name":"Raju","daily_wage_paise":60000}')::text, true);
select set_config('t.k1', public.upsert_contractor(current_setting('t.f')::uuid,
  jsonb_build_object('name', 'Ganesh', 'user_id', tests.get_user_id('con@x.in')))::text, true);

create temp table pj (k text primary key, j jsonb);
grant all on pj to authenticated;
insert into pj values
  ('in1',  jsonb_build_object('id', gen_random_uuid(), 'kind', 'in',  'at', now() - interval '3 days', 'lat', 19.10009, 'lng', 72.85)),
  ('out1', jsonb_build_object('id', gen_random_uuid(), 'kind', 'out', 'at', now() - interval '3 days' + interval '8 hours', 'lat', 19.1, 'lng', 72.85)),
  ('in2',  jsonb_build_object('id', gen_random_uuid(), 'kind', 'in',  'at', now() - interval '2 days', 'lat', 19.1045, 'lng', 72.85)),
  ('out2', jsonb_build_object('id', gen_random_uuid(), 'kind', 'out', 'at', now() - interval '2 days' + interval '1 hour')),
  ('in3',  jsonb_build_object('id', gen_random_uuid(), 'kind', 'in',  'at', now() - interval '1 day')),
  ('out3', jsonb_build_object('id', gen_random_uuid(), 'kind', 'out', 'at', now() - interval '1 day' + interval '1 hour')),
  ('in4',  jsonb_build_object('id', gen_random_uuid(), 'kind', 'in',  'at', now() - interval '40 minutes')),
  ('in5',  jsonb_build_object('id', gen_random_uuid(), 'kind', 'in',  'at', now() - interval '30 minutes')),
  ('out4', jsonb_build_object('id', gen_random_uuid(), 'kind', 'out', 'at', now() - interval '20 minutes')),
  ('in6',  jsonb_build_object('id', gen_random_uuid(), 'kind', 'in',  'at', now() - interval '5 minutes'));
update pj set j = j || jsonb_build_object('firm_id', current_setting('t.f'), 'project_id', current_setting('t.p'),
  'photo_paths', jsonb_build_array(current_setting('t.f') || '/attendance/' || (j ->> 'id') || '/0.jpg'));
insert into storage.objects (bucket_id, name)
select 'project-files', current_setting('t.f') || '/attendance/' || (j ->> 'id') || '/0.jpg' from pj
union all select 'project-files', current_setting('t.f') || '/attendance/00000000-0000-0000-0000-0000000000cc/g.jpg';
create function pg_temp.p(text) returns jsonb language sql as $$ select j from pj where k = $1 $$;

select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select public.record_punch(pg_temp.p('in1'));
select is((select off_site from public.punches where id = (pg_temp.p('in1') ->> 'id')::uuid), false, '10 m away is on site');
select public.record_punch(pg_temp.p('out1'));
select is((select day_type::text from public.attendance_days where worker_id = current_setting('t.w1')::uuid
           and date = ((now() - interval '3 days') at time zone 'Asia/Kolkata')::date), 'present', 'in + out → present');
select public.record_punch(pg_temp.p('in2'));
select is((select off_site and distance_m > 400 from public.punches where id = (pg_temp.p('in2') ->> 'id')::uuid), true, '500 m away is off site');
select public.record_punch(pg_temp.p('out2'));
select public.record_punch(pg_temp.p('in3'));
select is((select no_fix from public.punches where id = (pg_temp.p('in3') ->> 'id')::uuid), true, 'no location → no_fix');
select public.record_punch(pg_temp.p('out3'));

-- Review Focus #1: the same punch synced twice
select is(public.record_punch(pg_temp.p('in1'))::text, pg_temp.p('in1') ->> 'id', 'a repeated punch returns its id');
select is((select count(*)::int from public.punches where worker_id = current_setting('t.w1')::uuid), 6, 'and is stored once');

-- Review Focus #2: order and clock
select throws_ok(format($$ select public.record_punch(%L) $$, pg_temp.p('out4')), 'P0001', 'not_punched_in', 'out with nothing open');
select throws_ok(format($$ select public.record_punch(%L) $$, pg_temp.p('in4') || '{"photo_paths":[]}'), 'P0001', 'invalid_input', 'punch-in needs a selfie');
select public.record_punch(pg_temp.p('in4'));
select throws_ok(format($$ select public.record_punch(%L) $$, pg_temp.p('in5')), 'P0001', 'already_punched_in', 'second in while open');
select throws_ok(format($$ select public.record_punch(%L) $$, pg_temp.p('in5') || jsonb_build_object('kind', 'out', 'at', now() + interval '1 hour')),
  'P0001', 'invalid_time', 'an hour in the future is refused');

-- An office-set day is not overridden by a punch
select tests.clear_authentication();
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type, set_by_office)
values (current_setting('t.f')::uuid, current_setting('t.w1')::uuid, current_setting('t.p')::uuid,
        ((now() - interval '40 minutes') at time zone 'Asia/Kolkata')::date, 'absent', true);
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select public.record_punch(pg_temp.p('out4'));
select is((select day_type::text from public.attendance_days where worker_id = current_setting('t.w1')::uuid
           and date = ((now() - interval '40 minutes') at time zone 'Asia/Kolkata')::date), 'absent', 'office absent stays absent');

-- Contractor headcount
select tests.authenticate_as(tests.get_user_id('con@x.in'));
select throws_ok(format($$ select public.record_punch(%L) $$, pg_temp.p('in6')), 'P0001', 'invalid_input', 'contractor needs a headcount');
select set_config('t.kp', public.record_punch(pg_temp.p('in6') || '{"headcount":8}')::text, true);
select is((select headcount from public.punches where id = current_setting('t.kp')::uuid), 8, 'headcount recorded');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.confirm_headcount(current_setting('t.kp')::uuid, 7);
select is((select headcount_confirmed from public.punches where id = current_setting('t.kp')::uuid), 7, 'site engineer confirms 7');

-- Crew marking
select is(public.mark_crew_attendance(current_setting('t.p')::uuid, array[current_setting('t.w3')::uuid, current_setting('t.w4')::uuid],
  (now() at time zone 'Asia/Kolkata')::date, 'present', current_setting('t.f') || '/attendance/00000000-0000-0000-0000-0000000000cc/g.jpg', 19.1, 72.85), 2, 'two marked');
select is((select count(*)::int from public.attendance_days where worker_id in (current_setting('t.w3')::uuid, current_setting('t.w4')::uuid)
           and day_type = 'present' and set_by_office), 2, 'both present, set by the office');
select is((select count(*)::int from public.punches where worker_id = current_setting('t.w3')::uuid and marked_by = tests.get_user_id('se@x.in')), 1,
  'marker recorded');
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select throws_ok(format($$ select public.mark_crew_attendance(%L, array[%L]::uuid[], current_date, 'present', 'g.jpg', null, null) $$,
  current_setting('t.p'), current_setting('t.w3')), 'P0001', 'not_authorized', 'labour cannot mark crews');

-- Missed punch-out
select tests.clear_authentication();
insert into public.punches (id, firm_id, worker_id, project_id, kind, at, photo_paths)
values (gen_random_uuid(), current_setting('t.f')::uuid, current_setting('t.w5')::uuid, current_setting('t.p')::uuid, 'in', now() - interval '13 hours', '{x}');
select is(public.close_missed_punchouts(), 1, 'one shift closed');
select is((select day_type::text from public.attendance_days where worker_id = current_setting('t.w5')::uuid), 'missed_punch_out', 'missed punch-out');
select is(public.close_missed_punchouts(), 0, 'not closed twice');

-- Grace period: free roles still punch
update public.firms set status = 'trial', trial_ends_at = now() - interval '5 days' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select lives_ok(format($$ select public.record_punch(%L) $$, pg_temp.p('in5') || jsonb_build_object('at', now() - interval '2 minutes')),
  'labour punches in the grace period');

select * from finish();
rollback;
