-- Cross-firm isolation: a member of firm A never sees firm B's rows, and vice versa.
begin;
select plan(19);

-- Setup as postgres.
select tests.create_user('a@x.in');
select tests.create_user('b@x.in');
select tests.create_user('c@x.in');

insert into public.firms (id, name, created_by) values
  ('00000000-0000-0000-0000-0000000000fa', 'Firm A', tests.get_user_id('a@x.in')),
  ('00000000-0000-0000-0000-0000000000fb', 'Firm B', tests.get_user_id('b@x.in'));

insert into public.firm_memberships (firm_id, user_id, roles) values
  ('00000000-0000-0000-0000-0000000000fa', tests.get_user_id('a@x.in'), '{admin}'),
  ('00000000-0000-0000-0000-0000000000fb', tests.get_user_id('b@x.in'), '{admin}'),
  ('00000000-0000-0000-0000-0000000000fa', tests.get_user_id('c@x.in'), '{site_engineer}');

insert into public.audit_log (firm_id, table_name, row_id, action) values
  ('00000000-0000-0000-0000-0000000000fa', 'test', '1', 'INSERT'),
  ('00000000-0000-0000-0000-0000000000fb', 'test', '2', 'INSERT');

-- As A (admin of firm A).
select tests.authenticate_as(tests.get_user_id('a@x.in'));

select results_eq('select id from public.firms',
  $$ values ('00000000-0000-0000-0000-0000000000fa'::uuid) $$, 'A sees only firm A');
select is((select count(*)::int from public.firm_memberships where firm_id = '00000000-0000-0000-0000-0000000000fb'),
  0, 'A sees no memberships of firm B');
select is((select count(*)::int from public.audit_log where firm_id = '00000000-0000-0000-0000-0000000000fb'),
  0, 'A sees no audit rows of firm B');
select ok((select count(*) from public.audit_log where firm_id = '00000000-0000-0000-0000-0000000000fa') > 0,
  'A (admin) sees audit rows of firm A');
select is((select count(*)::int from public.profiles where id = tests.get_user_id('b@x.in')),
  0, 'A cannot see B''s profile');
select is((select count(*)::int from public.profiles where id = tests.get_user_id('c@x.in')),
  1, 'A sees C''s profile (same firm)');
select throws_ok($$ insert into public.firms (name) values ('X') $$, '42501', null,
  'A cannot insert firms directly');
select ok(public.has_permission('00000000-0000-0000-0000-0000000000fa', 'money.view'),
  'admin has money.view');
select ok(not public.has_permission('00000000-0000-0000-0000-0000000000fb', 'money.view'),
  'A has no permission in firm B');

-- As C (site engineer in firm A).
select tests.authenticate_as(tests.get_user_id('c@x.in'));
select ok(not public.has_permission('00000000-0000-0000-0000-0000000000fa', 'money.view'),
  'site_engineer lacks money.view by default');
select is((select count(*)::int from public.audit_log), 0, 'non-admin sees no audit rows');

-- Override: allow site_engineer money.view in firm A.
select tests.clear_authentication();
insert into public.role_permissions (firm_id, role, permission_key, allowed)
  values ('00000000-0000-0000-0000-0000000000fa', 'site_engineer', 'money.view', true);
select tests.authenticate_as(tests.get_user_id('c@x.in'));
select ok(public.has_permission('00000000-0000-0000-0000-0000000000fa', 'money.view'),
  'override grants money.view to site_engineer');

-- As B (admin of firm B): mirror image.
select tests.authenticate_as(tests.get_user_id('b@x.in'));
select results_eq('select id from public.firms',
  $$ values ('00000000-0000-0000-0000-0000000000fb'::uuid) $$, 'B sees only firm B');
select is((select count(*)::int from public.firm_memberships where firm_id = '00000000-0000-0000-0000-0000000000fa'),
  0, 'B sees no memberships of firm A');
select is((select count(*)::int from public.audit_log where firm_id = '00000000-0000-0000-0000-0000000000fa'),
  0, 'B sees no audit rows of firm A');
select is((select count(*)::int from public.profiles where id = tests.get_user_id('a@x.in')),
  0, 'B cannot see A''s profile');
select is((select count(*)::int from public.role_permissions where firm_id = '00000000-0000-0000-0000-0000000000fa'),
  0, 'B sees no permission overrides of firm A');
-- No update policy: the statement runs but touches zero rows.
select lives_ok($$ update public.firms set name = 'hacked' where id = '00000000-0000-0000-0000-0000000000fb' $$,
  'direct update runs without error');
select is((select name from public.firms where id = '00000000-0000-0000-0000-0000000000fb'),
  'Firm B', 'firm B name unchanged');

select * from finish();
rollback;
