-- Activity editing, dependencies (no loops), cascade rescheduling, progress logging rules.
begin;
select plan(22);

select tests.create_user('adm@x.in');
select tests.create_user('con@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
-- New firms are free since Stage 9; this test checks trial behaviour, so it puts the firm on a trial.
select tests.clear_authentication();
update public.firms set status = 'trial' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'con@x.in', null, '{contractor}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Proj P', '{"start_date":"2026-12-01"}')::text, true);
select set_config('t.q', public.create_project(current_setting('t.f')::uuid, 'Proj Q', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('con@x.in')]);

-- Activity ids by code
select set_config('t.a' || code, id::text, true) from public.activities where project_id = current_setting('t.p')::uuid;
select set_config('t.q1', id::text, true) from public.activities where project_id = current_setting('t.q')::uuid and code = '1';

-- Cascade reschedule: 6 moves 3 days later; 7 and 9 follow.
select ok(public.reschedule_activity(current_setting('t.a6')::uuid, '2026-12-10', '2026-12-13') >= 3, 'cascade moved at least 3 activities');
select is((select planned_start::text || ' ' || planned_end from public.activities where id = current_setting('t.a6')::uuid),
  '2026-12-10 2026-12-13', '6 moved');
select is((select planned_start::text || ' ' || planned_end from public.activities where id = current_setting('t.a7')::uuid),
  '2026-12-14 2026-12-18', '7 follows 6 and keeps 5 days');
select is((select planned_start from public.activities where id = current_setting('t.a9')::uuid), '2026-12-19'::date, '9 follows 7');

-- Review Focus #5: bad dates
select throws_ok(format($$ select public.reschedule_activity(%L, '2026-12-10', '2026-12-09') $$, current_setting('t.a6')),
  'P0001', 'invalid_dates', 'end before start');
select throws_ok(format($$ select public.reschedule_activity(%L, '2026-11-25', '2026-11-28') $$, current_setting('t.a6')),
  'P0001', 'invalid_dates', 'before the project start');

-- Review Focus #2: no loops
select throws_ok(format($$ select public.set_activity_dependencies(%L, array[%L]::uuid[]) $$, current_setting('t.a1'), current_setting('t.a2')),
  'P0001', 'dependency_cycle', '1 cannot wait on 2 (2 waits on 1)');
select throws_ok(format($$ select public.set_activity_dependencies(%L, array[%L]::uuid[]) $$, current_setting('t.a3'), current_setting('t.a3')),
  'P0001', 'dependency_cycle', 'cannot wait on itself');
select throws_ok(format($$ select public.set_activity_dependencies(%L, array[%L]::uuid[]) $$, current_setting('t.a3'), current_setting('t.q1')),
  'P0001', 'invalid_input', 'cannot wait on another project''s activity');

-- Add / reorder / delete
select set_config('t.ph2', phase_id::text, true) from public.activities where id = current_setting('t.a6')::uuid;
select set_config('t.new', public.add_activity(current_setting('t.ph2')::uuid, 'Wallpaper', 2)::text, true);
select is((select code from public.activities where id = current_setting('t.new')::uuid), '30', 'new activity gets code 30');
select public.reorder_activities(current_setting('t.ph2')::uuid,
  (select array_agg(id order by position desc) from public.activities where phase_id = current_setting('t.ph2')::uuid and parent_id is null));
select is((select position from public.activities where id = current_setting('t.new')::uuid), 1, 'reversed order: last becomes first');
select throws_ok(format($$ select public.delete_activity(%L) $$, current_setting('t.a27')), 'P0001', 'invalid_input', 'special activities cannot be deleted');
select lives_ok(format($$ select public.delete_activity(%L) $$, current_setting('t.a5')), 'standard activity deleted');
select is((select array_agg(depends_on_id) from public.activity_dependencies where activity_id = current_setting('t.a6')::uuid),
  array[current_setting('t.a3')::uuid], '6 now waits only on 3');

-- Progress logging
select public.update_activity(current_setting('t.a3')::uuid, jsonb_build_object('owner_id', tests.get_user_id('con@x.in')));
select public.log_activity_progress(current_setting('t.a1')::uuid, 'done', 30, null);
select is((select progress_pct::text || ' ' || (actual_end = current_date) from public.activities where id = current_setting('t.a1')::uuid),
  '100 true', 'done forces 100% and sets the actual end');
select lives_ok(format($$ select public.log_activity_progress(%L, 'skipped', 0, null) $$, current_setting('t.a11')), 'optional activity skipped');
select throws_ok(format($$ select public.log_activity_progress(%L, 'skipped', 0, null) $$, current_setting('t.a3')),
  'P0001', 'invalid_input', 'non-optional cannot be skipped');

select tests.authenticate_as(tests.get_user_id('con@x.in'));
select lives_ok(format($$ select public.log_activity_progress(%L, 'in_progress', 40, 'started') $$, current_setting('t.a3')),
  'contractor logs their own activity');
select is((select actual_start from public.activities where id = current_setting('t.a3')::uuid), current_date, 'actual start set');
select throws_ok(format($$ select public.log_activity_progress(%L, 'in_progress', 10, null) $$, current_setting('t.a4')),
  'P0001', 'not_authorized', 'contractor cannot log someone else''s activity');

-- Read-only firm: free roles keep working, core writes stop.
select tests.clear_authentication();
update public.firms set trial_ends_at = now() - interval '1 day' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('con@x.in'));
select lives_ok(format($$ select public.log_activity_progress(%L, 'in_progress', 60, null) $$, current_setting('t.a3')),
  'contractor can still log in the grace period');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.update_activity(%L, '{"name":"Renamed"}') $$, current_setting('t.a4')),
  'P0001', 'firm_read_only', 'core edits blocked in the grace period');

select * from finish();
rollback;
