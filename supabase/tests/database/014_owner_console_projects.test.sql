-- Owner console and firm status summary report active projects.
begin;
select plan(3);

select tests.create_user('owner@x.in');
insert into public.platform_admins (user_id) values (tests.get_user_id('owner@x.in'));
select tests.create_user('adm@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
-- New firms are free since Stage 9; this test checks the trial plan's project limit, so it puts the firm on a trial.
select tests.clear_authentication();
update public.firms set status = 'trial' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.create_project(current_setting('t.f')::uuid, 'One', '{"start_date":"2026-12-01"}');
select public.create_project(current_setting('t.f')::uuid, 'Two', '{"start_date":"2026-12-01"}');
select public.set_project_status(public.create_project(current_setting('t.f')::uuid, 'Three', '{"start_date":"2026-12-01"}'), 'archived');

select is((select active_projects from public.firm_status_summary(current_setting('t.f')::uuid)), 2, 'summary: 2 active (archived excluded)');
select is((select active_project_limit from public.firm_status_summary(current_setting('t.f')::uuid)), 5, 'trial limit 5');
select tests.authenticate_as(tests.get_user_id('owner@x.in'));
select is((select active_projects from public.admin_list_firms() where id = current_setting('t.f')::uuid), 2, 'owner console: 2 active');

select * from finish();
rollback;
