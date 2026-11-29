-- Stage 2 review fixes: removed members can't change snags/issues; scheduling follows dependencies in any
-- order; money is visible only with money.view (or to managers); moving the start date moves the plan.
begin;
select plan(11);

select tests.create_user('adm@x.in');
select tests.create_user('con@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'con@x.in', null, '{contractor}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Proj P',
  '{"start_date":"2026-12-01","budget_paise":182000000}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('con@x.in'), tests.get_user_id('se@x.in')]);
select set_config('t.a' || code, id::text, true) from public.activities where project_id = current_setting('t.p')::uuid;

-- 1. Removed members cannot change the status of their snags or issues.
select tests.authenticate_as(tests.get_user_id('con@x.in'));
select set_config('t.i', public.create_issue(current_setting('t.p')::uuid, 'Contractor issue', null)::text, true);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.s', public.create_snag(current_setting('t.a27')::uuid, 'Snag', null, tests.get_user_id('con@x.in'), null)::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);
select tests.authenticate_as(tests.get_user_id('con@x.in'));
select throws_ok(format($$ select public.set_issue_status(%L, 'closed') $$, current_setting('t.i')),
  'P0001', 'not_authorized', 'removed creator cannot close the issue');
select throws_ok(format($$ select public.set_snag_status(%L, 'closed') $$, current_setting('t.s')),
  'P0001', 'not_authorized', 'removed owner cannot close the snag');

-- 2. Scheduling follows dependencies even when a dependency sits later in position order.
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.ph1', phase_id::text, true) from public.activities where id = current_setting('t.a1')::uuid;
select public.reorder_activities(current_setting('t.ph1')::uuid, array[
  current_setting('t.a2')::uuid, current_setting('t.a1')::uuid, current_setting('t.a3')::uuid,
  current_setting('t.a4')::uuid, current_setting('t.a5')::uuid]);
select set_config('t.tpl', public.save_project_as_template(current_setting('t.p')::uuid, 'Reordered')::text, true);
select public.set_project_status(current_setting('t.p')::uuid, 'archived'); -- free a slot
select set_config('t.q', public.create_project(current_setting('t.f')::uuid, 'Proj Q', '{"start_date":"2026-12-01"}',
  current_setting('t.tpl')::uuid)::text, true);
select is((select planned_start from public.activities where project_id = current_setting('t.q')::uuid and code = '2'),
  (select planned_end + 1 from public.activities where project_id = current_setting('t.q')::uuid and code = '1'),
  'activity 2 starts after activity 1 although it is listed first');
select is((select max(planned_end) from public.activities where project_id = current_setting('t.q')::uuid),
  '2027-01-29'::date, 'whole plan still ends 29 Jan 2027');
select public.set_project_status(current_setting('t.p')::uuid, 'active');

-- 3. Money only with money.view (or to managers).
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((public.get_project(current_setting('t.p')::uuid) ->> 'budget_paise'), null, 'site engineer does not see the budget');
select is((public.get_project(current_setting('t.p')::uuid) ->> 'can_view_money')::boolean, false, 'flag says money hidden');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.create_variation(current_setting('t.p')::uuid, 'Extra loft', null, 4500000);
select is((public.get_project(current_setting('t.p')::uuid) ->> 'budget_paise')::bigint, 182000000::bigint, 'admin sees the budget');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.variations where project_id = current_setting('t.p')::uuid), 0,
  'site engineer cannot read variation amounts');
select tests.clear_authentication();
insert into public.role_permissions (firm_id, role, permission_key, allowed)
  values (current_setting('t.f')::uuid, 'site_engineer', 'money.view', true);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.variations where project_id = current_setting('t.p')::uuid), 1,
  'granting money.view shows variations');

-- 4. Moving the project start moves the whole plan by the same number of days.
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.update_project(current_setting('t.p')::uuid, 'Proj P', '{"start_date":"2026-12-08"}');
select is((select planned_start from public.activities where id = current_setting('t.a1')::uuid), '2026-12-08'::date,
  'activity 1 moved with the start');
select is((select planned_end from public.activities where id = current_setting('t.a29')::uuid), '2027-02-05'::date,
  'handover moved 7 days too');

select * from finish();
rollback;
