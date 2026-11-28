-- Owner console RPCs: platform-admin only, firm listing, trial/status/plan changes, export, settings, audit.
begin;
select plan(24);

-- Setup: platform owner + two firms.
select tests.create_user('owner@x.in');
insert into public.platform_admins (user_id) values (tests.get_user_id('owner@x.in'));

select tests.create_user('a@x.in');
select tests.authenticate_as(tests.get_user_id('a@x.in'));
select set_config('t.fa', public.create_firm('Firm A', null)::text, true);
select tests.clear_authentication();
select tests.create_user('b@x.in');
select tests.authenticate_as(tests.get_user_id('b@x.in'));
select set_config('t.fb', public.create_firm('Firm B', null)::text, true);

-- A normal user (b) cannot call any admin function.
select throws_ok($$ select * from public.admin_list_firms() $$, 'P0001', 'not_authorized', 'list blocked');
select throws_ok(format($$ select public.admin_set_firm_status(%L, 'active') $$, current_setting('t.fa')), 'P0001', 'not_authorized', 'status blocked');
select throws_ok(format($$ select public.admin_extend_trial(%L, 10) $$, current_setting('t.fa')), 'P0001', 'not_authorized', 'extend blocked');
select throws_ok(format($$ select public.admin_set_plan(%L, 'growth', 0, 0) $$, current_setting('t.fa')), 'P0001', 'not_authorized', 'plan blocked');
select throws_ok(format($$ select public.admin_export_firm(%L) $$, current_setting('t.fa')), 'P0001', 'not_authorized', 'export blocked');
select throws_ok($$ select public.admin_set_platform_setting('seller_gstin', '"x"') $$, 'P0001', 'not_authorized', 'settings blocked');

-- As the platform owner.
select tests.authenticate_as(tests.get_user_id('owner@x.in'));
select is((select count(*)::int from public.admin_list_firms()
           where id in (current_setting('t.fa')::uuid, current_setting('t.fb')::uuid)), 2, 'owner sees both firms');
select is((select count(*)::int from public.admin_list_firms()), (select count(*)::int from public.firms),
  'owner sees every firm');
select is((select core_users from public.admin_list_firms() where id = current_setting('t.fa')::uuid), 1, 'core user count');

-- Extend an expired trial.
select tests.clear_authentication();
update public.firms set trial_ends_at = now() - interval '5 days', status = 'past_due', past_due_since = now()
  where id = current_setting('t.fa')::uuid;
select tests.authenticate_as(tests.get_user_id('owner@x.in'));
select lives_ok(format($$ select public.admin_extend_trial(%L, 10) $$, current_setting('t.fa')), 'extend trial by 10 days');
select ok((select trial_ends_at between now() + interval '10 days' - interval '1 minute' and now() + interval '10 days' + interval '1 minute'
           from public.firms where id = current_setting('t.fa')::uuid), 'trial now ends in 10 days');
select is((select status::text from public.firms where id = current_setting('t.fa')::uuid), 'trial', 'status back to trial');
select throws_ok(format($$ select public.admin_extend_trial(%L, 0) $$, current_setting('t.fa')), 'P0001', 'invalid_input', '0 days rejected');

-- past_due bookkeeping.
select public.admin_set_firm_status(current_setting('t.fa')::uuid, 'past_due');
select isnt((select past_due_since from public.firms where id = current_setting('t.fa')::uuid), null, 'past_due sets past_due_since');
select public.admin_set_firm_status(current_setting('t.fa')::uuid, 'active');
select is((select past_due_since from public.firms where id = current_setting('t.fa')::uuid), null, 'active clears past_due_since');

-- Export covers firm-scoped tables and nothing from other firms.
select ok(public.admin_export_firm(current_setting('t.fa')::uuid) ? 'firm', 'export has firm');
select ok(public.admin_export_firm(current_setting('t.fa')::uuid) ? 'firm_memberships', 'export has memberships');
select ok(public.admin_export_firm(current_setting('t.fa')::uuid) ? 'invitations', 'export has invitations');
select ok(position(current_setting('t.fb') in public.admin_export_firm(current_setting('t.fa')::uuid)::text) = 0,
  'export contains no firm B data');

-- Platform settings.
select lives_ok($$ select public.admin_set_platform_setting('seller_gstin', '"27AAPFU0939F1ZV"') $$, 'known setting saved');
select throws_ok($$ select public.admin_set_platform_setting('nope', '1') $$, 'P0001', 'invalid_input', 'unknown setting rejected');

-- Status changes are audited.
select ok((select count(*) from public.audit_log
           where table_name = 'firms' and row_id = current_setting('t.fa') and action = 'UPDATE') >= 1,
  'firm status change audited');

-- Plan change with extras.
select lives_ok(format($$ select public.admin_set_plan(%L, 'growth', 2, 1) $$, current_setting('t.fa')), 'set growth + 2 seats');
select tests.clear_authentication(); -- core_user_limit is internal (not callable by clients)
select is(public.core_user_limit(current_setting('t.fa')::uuid), 8, 'growth 6 + 2 extra = 8');

select * from finish();
rollback;
