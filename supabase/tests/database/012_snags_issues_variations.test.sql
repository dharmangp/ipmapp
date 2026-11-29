-- Snag list with the Snag Rectification rule, issues (with reopen), variations.
begin;
select plan(16);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('out@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'out@x.in', null, '{labour}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Proj P', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);
select set_config('t.a' || code, id::text, true) from public.activities where project_id = current_setting('t.p')::uuid;

-- Snags
select set_config('t.s1', public.create_snag(current_setting('t.a27')::uuid, 'Chipped laminate', 'Kitchen', null, '2027-01-20')::text, true);
select isnt(nullif(current_setting('t.s1'), ''), null, 'snag added on the walkthrough');
select throws_ok(format($$ select public.create_snag(%L, 'x', null, null, null) $$, current_setting('t.a3')),
  'P0001', 'invalid_input', 'snags only on the walkthrough activity');
select throws_ok(format($$ select public.log_activity_progress(%L, 'done', 100, null) $$, current_setting('t.a28')),
  'P0001', 'open_snags', 'rectification cannot finish with an open snag');
select lives_ok(format($$ select public.set_snag_status(%L, 'closed') $$, current_setting('t.s1')), 'snag closed');
select lives_ok(format($$ select public.log_activity_progress(%L, 'done', 100, null) $$, current_setting('t.a28')), 'now it can finish');

-- Review Focus #3: reopening or adding a snag reverts 28.
select public.set_snag_status(current_setting('t.s1')::uuid, 'open');
select is((select status::text from public.activities where id = current_setting('t.a28')::uuid), 'in_progress', 'reopen → 28 back in progress');
select is((select progress_pct from public.activities where id = current_setting('t.a28')::uuid), 90, '28 at 90%');
select throws_ok(format($$ select public.log_activity_progress(%L, 'done', 100, null) $$, current_setting('t.a28')),
  'P0001', 'open_snags', 'blocked again');
select public.set_snag_status(current_setting('t.s1')::uuid, 'closed');
select public.log_activity_progress(current_setting('t.a28')::uuid, 'done', 100, null);
select public.create_snag(current_setting('t.a27')::uuid, 'Loose handle', 'Bedroom', null, null);
select is((select status::text from public.activities where id = current_setting('t.a28')::uuid), 'in_progress', 'new snag → 28 back in progress');

-- Issues
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.i', public.create_issue(current_setting('t.p')::uuid, 'Leak near sink', 'Under the counter')::text, true);
select isnt(nullif(current_setting('t.i'), ''), null, 'member raises an issue');
select public.set_issue_status(current_setting('t.i')::uuid, 'closed');
select isnt((select closed_at from public.issues where id = current_setting('t.i')::uuid), null, 'closing sets closed_at');
select public.set_issue_status(current_setting('t.i')::uuid, 'open');
select is((select closed_at from public.issues where id = current_setting('t.i')::uuid), null, 'reopening clears closed_at');
select tests.authenticate_as(tests.get_user_id('out@x.in'));
select throws_ok(format($$ select public.create_issue(%L, 'x', null) $$, current_setting('t.p')),
  'P0001', 'not_authorized', 'someone not on the project cannot raise issues');

-- Variations
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.v', public.create_variation(current_setting('t.p')::uuid, 'Smaller wardrobe', null, -500000)::text, true);
select isnt(nullif(current_setting('t.v'), ''), null, 'negative variation allowed');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.create_variation(%L, 'x', null, 100) $$, current_setting('t.p')),
  'P0001', 'not_authorized', 'only managers create variations');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.set_variation_status(current_setting('t.v')::uuid, 'approved');
select isnt((select decided_at from public.variations where id = current_setting('t.v')::uuid), null, 'approval sets decided_at');

select * from finish();
rollback;
