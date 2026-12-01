-- Review fixes: only admins touch the admin role or permission overrides; internal helpers are not
-- callable by clients; the sign-up bootstrap keys on "a firm I created"; extend-trial only for trial-like firms.
begin;
select plan(23);

-- Setup: admin + a project manager who was given members.manage.
select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.set_role_permission(current_setting('t.f')::uuid, 'project_manager', 'members.manage', true);

-- #1: a non-admin with members.manage cannot reach the admin role or overrides.
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.update_member_roles(%L, %L, '{admin}') $$, current_setting('t.f'), tests.get_user_id('pm@x.in')),
  'P0001', 'not_authorized', 'manager cannot make themselves admin');
select throws_ok(format($$ select public.update_member_roles(%L, %L, '{admin}') $$, current_setting('t.f'), tests.get_user_id('se@x.in')),
  'P0001', 'not_authorized', 'manager cannot make someone else admin');
select throws_ok(format($$ select public.update_member_roles(%L, %L, '{project_manager}') $$, current_setting('t.f'), tests.get_user_id('adm@x.in')),
  'P0001', 'not_authorized', 'manager cannot demote an admin');
select throws_ok(format($$ select public.remove_member(%L, %L) $$, current_setting('t.f'), tests.get_user_id('adm@x.in')),
  'P0001', 'not_authorized', 'manager cannot remove an admin');
select throws_ok(format($$ select public.invite_member(%L, 'new@x.in', null, '{admin}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'manager cannot invite an admin');
select throws_ok(format($$ select public.set_role_permission(%L, 'project_manager', 'money.view', true) $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'manager cannot change permission overrides');
select throws_ok(format($$ select public.update_member_roles(%L, %L, '{project_manager,accountant}') $$, current_setting('t.f'), tests.get_user_id('pm@x.in')),
  'P0001', 'not_authorized', 'manager cannot change their own roles');
-- …but can still do the delegated job.
select lives_ok(format($$ select public.invite_member(%L, null, '9876500002', '{labour}') $$, current_setting('t.f')),
  'manager can invite labour');
select lives_ok(format($$ select public.update_member_roles(%L, %L, '{site_engineer,rider}') $$, current_setting('t.f'), tests.get_user_id('se@x.in')),
  'manager can change a non-admin member''s roles');

-- #3: internal helpers are not callable by clients.
select tests.clear_authentication();
select is_empty($$
  select p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('anon', p.oid, 'execute') and p.proname <> 'public_invoice' $$,
  'anon can execute no public function except the shared-invoice view');
select ok(not has_function_privilege('authenticated', 'public.firm_write_mode(uuid, timestamptz)', 'execute'), 'firm_write_mode internal');
select ok(not has_function_privilege('authenticated', 'public.core_user_count(uuid)', 'execute'), 'core_user_count internal');
select ok(not has_function_privilege('authenticated', 'public.core_user_limit(uuid)', 'execute'), 'core_user_limit internal');
select ok(not has_function_privilege('authenticated', 'public.core_seats_in_use(uuid)', 'execute'), 'core_seats_in_use internal');
select ok(not has_function_privilege('authenticated', 'public.active_admin_count(uuid)', 'execute'), 'active_admin_count internal');
select ok(not has_function_privilege('authenticated', 'public.assert_firm_writable(uuid, boolean)', 'execute'), 'assert_firm_writable internal');
select ok(has_function_privilege('authenticated', 'public.invite_member(uuid, text, text, public.app_role[])', 'execute'), 'client RPCs still callable');
select ok(has_function_privilege('authenticated', 'public.has_permission(uuid, text)', 'execute'), 'RLS helpers still callable');

-- #4: bootstrap keys on "a firm I created", not "any membership".
select tests.create_user('free@x.in', null, '{"firm_name":"Sharma Interiors"}');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'free@x.in', null, '{contractor}');
select tests.authenticate_as(tests.get_user_id('free@x.in'));
select isnt(public.bootstrap_firm_from_signup(), null, 'invited designer still gets their own firm');
select tests.clear_authentication();
select is((select count(*)::int from public.firms where name = 'Sharma Interiors'), 1, 'own firm created once');

-- Removed owner does not get a duplicate firm.
update public.firm_memberships set status = 'removed'
  where user_id = tests.get_user_id('free@x.in') and firm_id = (select id from public.firms where name = 'Sharma Interiors');
select tests.authenticate_as(tests.get_user_id('free@x.in'));
select public.bootstrap_firm_from_signup();
select tests.clear_authentication();
select is((select count(*)::int from public.firms where name = 'Sharma Interiors'), 1, 'no duplicate after removal');

-- #6: extend trial is refused for active and free-forever firms.
select tests.create_user('owner@x.in');
insert into public.platform_admins (user_id) values (tests.get_user_id('owner@x.in'));
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('owner@x.in'));
select throws_ok(format($$ select public.admin_extend_trial(%L, 7) $$, current_setting('t.f')),
  'P0001', 'invalid_input', 'cannot extend a free-forever firm');
select tests.clear_authentication();
select is((select status::text from public.firms where id = current_setting('t.f')::uuid), 'free_forever', 'still free-forever');

select * from finish();
rollback;
