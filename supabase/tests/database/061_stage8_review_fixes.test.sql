-- Stage 8 review fixes: a project's budget is not readable through the API (Ask IPMAPP reads tables as the person),
-- only through the RPCs that already hide it from people without money rights.
begin;
select plan(3);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  '{"start_date":"2026-11-02","budget_paise":180000000}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok($$ select budget_paise from public.projects $$, '42501', null, 'a site engineer cannot read project budgets directly');
select is((select name from public.projects where id = current_setting('t.p')::uuid), 'Sharma Residence', 'other project columns stay readable');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is((public.get_project(current_setting('t.p')::uuid) ->> 'budget_paise')::bigint, 180000000::bigint, 'the admin still gets the budget from get_project');

select * from finish();
rollback;
