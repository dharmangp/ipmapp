-- Project lifecycle: creation from template + scheduling, progress, health, active-project limit,
-- members, list, get, save-as-template.
begin;
select plan(29);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('other@x.in');
select tests.authenticate_as(tests.get_user_id('other@x.in'));
select public.create_firm('Other Firm', null);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
-- New firms are free since Stage 9; this test checks trial behaviour, so it puts the firm on a trial.
select tests.clear_authentication();
update public.firms set status = 'trial' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');

select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  '{"start_date":"2026-12-01","client_name":"Mr Sharma","budget_paise":182000000}'::jsonb)::text, true);
select isnt(nullif(current_setting('t.p'), ''), null, 'project created');
select is((select count(*)::int from public.activities where project_id = current_setting('t.p')::uuid), 29, '29 activities');
select is((select count(*)::int from public.project_phases where project_id = current_setting('t.p')::uuid), 5, '5 phases');
select is((select planned_start::text || ' ' || planned_end from public.activities where project_id = current_setting('t.p')::uuid and code = '1'),
  '2026-12-01 2026-12-01', 'activity 1 dates');
select is((select planned_start::text || ' ' || planned_end from public.activities where project_id = current_setting('t.p')::uuid and code = '3'),
  '2026-12-03 2026-12-06', 'activity 3 dates');
select is((select planned_end from public.activities where project_id = current_setting('t.p')::uuid and code = '29'),
  '2027-01-29'::date, 'plan ends 29 Jan 2027');
select is((select count(*)::int from public.activity_dependencies d join public.activities a on a.id = d.activity_id
           where a.project_id = current_setting('t.p')::uuid and a.code = '26'), 4, '26 has 4 dependencies');
select ok(exists (select 1 from public.project_members where project_id = current_setting('t.p')::uuid and user_id = auth.uid()),
  'creator is a project member');
select is((select jsonb_array_length(public.get_project(current_setting('t.p')::uuid) -> 'phases')), 5, 'get_project returns 5 phases');

-- Progress and health (internal functions, read as the database owner)
select tests.clear_authentication();
select is(public.project_progress(current_setting('t.p')::uuid), 0, 'nothing done → 0%');
select is(public.project_health(current_setting('t.p')::uuid, '2026-11-30'), 'green', 'no target, nothing overdue → green');
update public.activities set status = 'done' where project_id = current_setting('t.p')::uuid and code in ('1', '2');
select is(public.project_progress(current_setting('t.p')::uuid), round(200.0 / 83)::int, 'duration-weighted: 2 of 83 days done');
select is(public.project_health(current_setting('t.p')::uuid, '2026-12-10'), 'amber', 'overdue activities → amber');
update public.projects set target_date = '2027-01-01' where id = current_setting('t.p')::uuid;
select is(public.project_health(current_setting('t.p')::uuid, '2026-11-30'), 'red', 'finish > target + 7 → red');
update public.projects set target_date = '2027-01-25' where id = current_setting('t.p')::uuid;
select is(public.project_health(current_setting('t.p')::uuid, '2026-11-30'), 'amber', 'finish 4 days late → amber');
update public.projects set target_date = '2027-02-05' where id = current_setting('t.p')::uuid;
select is(public.project_health(current_setting('t.p')::uuid, '2026-11-30'), 'green', 'finish before target → green');

-- Review Focus #5: all skipped → 0%, not an error; bad dates.
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.q', public.create_project(current_setting('t.f')::uuid, 'Skip Test', '{"start_date":"2026-12-01"}')::text, true);
select tests.clear_authentication();
update public.activities set status = 'skipped' where project_id = current_setting('t.q')::uuid;
select is(public.project_progress(current_setting('t.q')::uuid), 0, 'every activity skipped → 0%');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.create_project(%L, 'Bad', '{"start_date":"2026-12-01","target_date":"2026-11-30"}') $$, current_setting('t.f')),
  'P0001', 'invalid_dates', 'target before start');
select throws_ok(format($$ select public.create_project(%L, 'No start', '{}') $$, current_setting('t.f')),
  'P0001', 'invalid_input', 'start date required');

-- Review Focus #4: active-project limit (trial → starter 5). Already 2.
select public.create_project(current_setting('t.f')::uuid, 'P3', '{"start_date":"2026-12-01"}');
select public.create_project(current_setting('t.f')::uuid, 'P4', '{"start_date":"2026-12-01"}');
select public.create_project(current_setting('t.f')::uuid, 'P5', '{"start_date":"2026-12-01"}');
select throws_ok(format($$ select public.create_project(%L, 'P6', '{"start_date":"2026-12-01"}') $$, current_setting('t.f')),
  'P0001', 'project_limit_reached', '6th active project refused');
select lives_ok(format($$ select public.set_project_status(%L, 'archived') $$, current_setting('t.q')), 'archive frees a slot');
select lives_ok(format($$ select public.create_project(%L, 'P6', '{"start_date":"2026-12-01"}') $$, current_setting('t.f')), 'now 6th allowed');
select throws_ok(format($$ select public.set_project_status(%L, 'active') $$, current_setting('t.q')),
  'P0001', 'project_limit_reached', 'reactivating at the limit refused');
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select lives_ok(format($$ select public.create_project(%L, 'P7', '{"start_date":"2026-12-01"}') $$, current_setting('t.f')), 'free-forever: no limit');

-- Rights and members
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.create_project(%L, 'Nope', '{"start_date":"2026-12-01"}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'site engineer cannot create projects');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.set_project_members(%L, array[%L]::uuid[]) $$, current_setting('t.p'), tests.get_user_id('other@x.in')),
  'P0001', 'invalid_input', 'cannot add someone from another firm');
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select ok(public.can_view_project(current_setting('t.p')::uuid), 'added member can view');
select is((select count(*)::int from public.list_projects(current_setting('t.f')::uuid)), 1, 'SE lists only their project');

-- Save as template
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.t', public.save_project_as_template(current_setting('t.p')::uuid, 'Kitchen only')::text, true);
select is((select count(*)::int from public.template_activities where template_id = current_setting('t.t')::uuid), 29, 'template has 29 rows');

select * from finish();
rollback;
