-- Expenses and petty cash: slips with photos, caps, approval by someone else, balances.
begin;
select plan(17);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in'), tests.get_user_id('pm@x.in')]);
select tests.clear_authentication();
select set_config('t.h', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and name = 'Site expenses'), true);
select set_config('t.e1', '00000000-0000-0000-0000-0000000000e1', true);
insert into storage.objects (bucket_id, name) values
  ('project-files', current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000e1/0.jpg'),
  ('project-files', current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000e3/0.jpg'),
  ('project-files', current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000ee/0.jpg');

create temp table exp_input on commit drop as
select jsonb_build_object('id', current_setting('t.e1'), 'project_id', current_setting('t.p'), 'cost_head_id', current_setting('t.h'),
  'amount_paise', 60000, 'spent_on', (now() at time zone 'Asia/Kolkata')::date, 'description', 'Tea and snacks', 'petty_cash', true,
  'photo_paths', jsonb_build_array(current_setting('t.f') || '/expenses/' || current_setting('t.e1') || '/0.jpg')) as j;
grant select on exp_input to authenticated;

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(public.record_expense((select j from exp_input))::text, current_setting('t.e1'), 'site engineer records a petty-cash slip');
select is(public.record_expense((select j from exp_input))::text, current_setting('t.e1'), 'the same call again returns the same id');
select is((select count(*)::int || ':' || min(status::text) from public.expenses), '1:submitted', 'stored once, submitted');
select throws_ok(format($$ select public.record_expense(%L) $$,
  (select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000e2', 'photo_paths', '[]'::jsonb) from exp_input)),
  'P0001', 'invalid_input', 'petty cash needs a photo');
select throws_ok(format($$ select public.record_expense(%L) $$,
  (select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000e2') from exp_input)),
  'P0001', 'invalid_input', 'a photo from another expense''s folder is refused');
select throws_ok(format($$ select public.record_expense(%L) $$,
  (select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000e3', 'spent_on', (now() at time zone 'Asia/Kolkata')::date + 1,
     'photo_paths', jsonb_build_array(current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000e3/0.jpg')) from exp_input)),
  'P0001', 'invalid_time', 'a future date is refused');

-- Cap at ₹500: a ₹600 expense is over the cap.
select tests.clear_authentication();
update public.firms set expense_cap_paise = 50000 where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.record_expense((select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000e3',
  'photo_paths', jsonb_build_array(current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000e3/0.jpg')) from exp_input));
select ok((select over_cap from public.expenses where id = '00000000-0000-0000-0000-0000000000e3'), 'over the firm cap is flagged');
select ok(not (select over_cap from public.expenses where id = current_setting('t.e1')::uuid), 'recorded before the cap: not flagged');

select throws_ok(format($$ select public.decide_expense(%L, true, null) $$, current_setting('t.e1')),
  'P0001', 'not_authorized', 'site engineer cannot approve');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select is((select count(*)::int from public.list_expenses(current_setting('t.f')::uuid, 'to_approve')), 2, 'PM sees two to approve');
select public.decide_expense(current_setting('t.e1')::uuid, true, null);
select is((select status::text from public.expenses where id = current_setting('t.e1')::uuid), 'approved', 'PM approves');
select throws_ok($$ select public.decide_expense('00000000-0000-0000-0000-0000000000e3', false, '') $$,
  'P0001', 'invalid_input', 'rejecting needs a reason');
select public.decide_expense('00000000-0000-0000-0000-0000000000e3', false, 'No bill');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.update_expense(%L) $$, (select j || '{"amount_paise":70000}'::jsonb from exp_input)),
  'P0001', 'invalid_state', 'an approved expense cannot be edited');

-- Own expense: a PM cannot approve their own.
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.record_expense((select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000ee', 'petty_cash', false,
  'photo_paths', jsonb_build_array(current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000ee/0.jpg')) from exp_input));
select throws_ok($$ select public.decide_expense('00000000-0000-0000-0000-0000000000ee', true, null) $$,
  'P0001', 'not_authorized', 'nobody approves their own expense (unless admin)');

-- Petty cash balance: top-up 2000 − approved 600 − rejected (not counted).
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select public.add_petty_cash(current_setting('t.f')::uuid, tests.get_user_id('se@x.in'), 'topup', 200000, current_date, 'Float');
select is(public.petty_cash_balance(current_setting('t.f')::uuid, tests.get_user_id('se@x.in')), 140000::bigint,
  'balance = top-up − slips not rejected');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(public.petty_cash_balance(current_setting('t.f')::uuid, tests.get_user_id('se@x.in')), 140000::bigint, 'the holder sees their balance');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.petty_cash_balance(%L, %L) $$, current_setting('t.f'), tests.get_user_id('se@x.in')),
  'P0001', 'not_authorized', 'someone else''s balance is private');

select * from finish();
rollback;
