-- Stage 9 (owner decision, 2 Dec 2026): no payment module. Every firm is free_forever, with no trial wall and no limits.
begin;
select plan(9);

select tests.create_user('adm@x.in');
select tests.create_user('owner@x.in');
insert into public.platform_admins (user_id) values (tests.get_user_id('owner@x.in'));
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();

select is((select status::text from public.firms where id = current_setting('t.f')::uuid), 'free_forever', 'a new firm is free');
select is(public.firm_write_mode(current_setting('t.f')::uuid), 'full', 'with full write access');
select is(public.core_user_limit(current_setting('t.f')::uuid), null, 'and no core-user limit');
select is(public.active_project_limit(current_setting('t.f')::uuid), null, 'and no project limit');

-- many projects and core users
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select lives_ok(format($$ select public.create_project(%L, 'P' || g, '{"start_date":"2026-12-01"}') from generate_series(1, 6) g $$,
  current_setting('t.f')), '6 active projects (more than the old starter limit of 5) are fine');
select lives_ok(format($$ select public.invite_member(%L, 'u' || g || '@x.in', null, '{site_engineer}') from generate_series(1, 4) g $$,
  current_setting('t.f')), '4 more core users (beyond the old limit of 3) are fine');

-- a firm that was read-only from a lapsed trial is writable again, with its data
select tests.clear_authentication();
update public.firms set status = 'trial', trial_ends_at = now() - interval '60 days' where id = current_setting('t.f')::uuid;
select is(public.firm_write_mode(current_setting('t.f')::uuid), 'none', 'a lapsed trial is read-only');
update public.firms set status = 'free_forever', past_due_since = null where status in ('trial', 'past_due');  -- the migration's step
select is(public.firm_write_mode(current_setting('t.f')::uuid) || '/' || (select count(*) from public.projects where firm_id = current_setting('t.f')::uuid),
  'full/6', 'after the switch it is writable again and every project is still there');

select tests.authenticate_as(tests.get_user_id('owner@x.in'));
select throws_ok(format($$ select public.admin_extend_trial(%L, 14) $$, current_setting('t.f')), 'P0001', 'invalid_input',
  'a free firm cannot be put back on a trial');

select * from finish();
rollback;
