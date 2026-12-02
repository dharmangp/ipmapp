-- Stage 8: the DPR's work-done text, and saving an AI project proposal in one transaction.
begin;
select plan(11);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Plain', '{"start_date":"2026-11-02"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);

-- DPR work done
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.save_dpr(current_setting('t.p')::uuid, current_date, '{"work_done":"Tiling done in kitchen"}');
select is(public.get_dpr(current_setting('t.p')::uuid, current_date) ->> 'work_done', 'Tiling done in kitchen', 'the DPR keeps the work-done text');
select public.save_dpr(current_setting('t.p')::uuid, current_date, '{"safety":"ok"}');
select is(public.get_dpr(current_setting('t.p')::uuid, current_date) ->> 'work_done', 'Tiling done in kitchen', 'saving without the key keeps it');

-- the proposal
select tests.clear_authentication();
select set_config('t.tpl', (select id::text from public.project_templates where firm_id = current_setting('t.f')::uuid and is_default), true);
select set_config('t.n', (select count(*)::text from public.template_activities where template_id = current_setting('t.tpl')::uuid), true);
select set_config('t.skip', (select min(code) from public.template_activities where template_id = current_setting('t.tpl')::uuid and optional), true);
select set_config('t.long', (select min(code) from public.template_activities where template_id = current_setting('t.tpl')::uuid and not optional), true);
select set_config('t.head', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid order by position limit 1), true);
select set_config('t.prop', jsonb_build_object(
  'template_id', current_setting('t.tpl'),
  'skip_codes', jsonb_build_array(current_setting('t.skip')),
  'days', jsonb_build_object(current_setting('t.long'), 5),
  'add', '[{"phase_no": 3, "name": "Wallpaper", "days": 2}]'::jsonb,
  'budget', jsonb_build_array(jsonb_build_object('cost_head_id', current_setting('t.head'), 'amount_paise', 1500000)))::text, true);

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select set_config('t.q', public.create_project_from_proposal(current_setting('t.f')::uuid, 'AI House', '{"start_date":"2026-12-07"}',
  current_setting('t.prop')::jsonb)::text, true);
select tests.clear_authentication();
select is((select count(*)::text from public.activities where project_id = current_setting('t.q')::uuid),
  (current_setting('t.n')::int + 1)::text, 'every template activity plus the added one');
select is((select status::text from public.activities where project_id = current_setting('t.q')::uuid and code = current_setting('t.skip')),
  'skipped', 'the skipped optional activity is marked skipped');
select is((select planned_end - planned_start + 1 from public.activities where project_id = current_setting('t.q')::uuid and code = current_setting('t.long')),
  5, 'the changed duration is used');
select is((select ph.position from public.activities a join public.project_phases ph on ph.id = a.phase_id
           where a.project_id = current_setting('t.q')::uuid and a.name = 'Wallpaper'), 3, 'the added activity is in phase 3');
select is((select amount_paise from public.project_budgets where project_id = current_setting('t.q')::uuid), 1500000::bigint, 'the budget is saved');

-- refusals leave nothing behind
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.create_project_from_proposal(%L, 'Bad', '{"start_date":"2026-12-07"}', %L) $$, current_setting('t.f'),
  jsonb_build_object('skip_codes', '["NOPE"]'::jsonb)), 'P0001', 'invalid_input', 'an unknown skip code is refused');
select throws_ok(format($$ select public.create_project_from_proposal(%L, 'Bad', '{"start_date":"2026-12-07"}', %L) $$, current_setting('t.f'),
  jsonb_build_object('days', jsonb_build_object(current_setting('t.long'), 0))), 'P0001', 'invalid_input', 'zero days are refused');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.create_project_from_proposal(%L, 'Bad', '{"start_date":"2026-12-07"}', '{}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'a site engineer cannot create projects');
select tests.clear_authentication();
insert into public.role_permissions (firm_id, role, permission_key, allowed)
values (current_setting('t.f')::uuid, 'project_manager', 'budgets.manage', false)
on conflict (firm_id, role, permission_key) do update set allowed = false;
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.create_project_from_proposal(%L, 'Bad', '{"start_date":"2026-12-07"}', %L) $$, current_setting('t.f'),
  jsonb_build_object('budget', current_setting('t.prop')::jsonb -> 'budget')), 'P0001', 'not_authorized',
  'a budget without budgets.manage is refused');
-- (each throws_ok runs in a savepoint, so a refused save leaves no project behind)

select * from finish();
rollback;
