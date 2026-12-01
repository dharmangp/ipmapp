-- Firm billing profile, cost heads, project budgets and the vendor master with bank details.
begin;
select plan(16);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('pur@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'pur@x.in', null, '{purchase_manager}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('pm@x.in')]);
select tests.clear_authentication();
select set_config('t.mat', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'material'), true);
select set_config('t.lab', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'labour'), true);
select set_config('t.site', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and name = 'Site expenses'), true);

-- Firm profile
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select lives_ok(format($$ select public.update_firm_profile(%L, '{"legal_name":"Mehta Interiors LLP","gstin":"27AAPFU0939F1ZV","state_code":"27","address":"Andheri, Mumbai","bank_account":"50100123","bank_ifsc":"HDFC0001234","expense_cap_paise":500000}') $$,
  current_setting('t.f')), 'admin saves the profile');
select throws_ok(format($$ select public.update_firm_profile(%L, '{"gstin":"27AAPFU0939F1ZV","state_code":"29"}') $$, current_setting('t.f')),
  'P0001', 'invalid_gstin', 'state code must match the GSTIN');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is(public.get_firm_profile(current_setting('t.f')::uuid) ->> 'bank_account', '50100123', 'accountant sees the bank account');
select throws_ok(format($$ select public.update_firm_profile(%L, '{"legal_name":"X Ltd"}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'accountant cannot edit the profile');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(public.get_firm_profile(current_setting('t.f')::uuid) ->> 'bank_account', null, 'site engineer does not see the bank account');
select is(public.get_firm_profile(current_setting('t.f')::uuid) ->> 'state_code', '27', 'site engineer sees the state');

-- Budgets
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.set_project_budgets(current_setting('t.p')::uuid,
  jsonb_build_object(current_setting('t.mat'), 10000000, current_setting('t.site'), 500000));
select is((select count(*)::int from public.project_budgets where project_id = current_setting('t.p')::uuid), 2, 'two budget rows');
select public.set_project_budgets(current_setting('t.p')::uuid, jsonb_build_object(current_setting('t.mat'), 0));
select is((select array_agg(cost_head_id::text) from public.project_budgets where project_id = current_setting('t.p')::uuid),
  array[current_setting('t.site')], 'sending 0 removes that head only');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.set_project_budgets(%L, %L) $$, current_setting('t.p'), jsonb_build_object(current_setting('t.mat'), 1)),
  'P0001', 'not_authorized', 'site engineer cannot set budgets');

-- Cost heads
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select throws_ok(format($$ select public.upsert_cost_head(%L, %L) $$, current_setting('t.f'),
  jsonb_build_object('id', current_setting('t.lab'), 'name', 'Labour', 'active', false)),
  'P0001', 'invalid_input', 'a system head cannot be switched off');
select isnt(public.upsert_cost_head(current_setting('t.f')::uuid, '{"name":"Security","position":9}'), null, 'a new head is added');
select throws_ok(format($$ select public.upsert_cost_head(%L, '{"name":"security"}') $$, current_setting('t.f')),
  'P0001', 'invalid_input', 'duplicate head name');

-- Vendors
select tests.authenticate_as(tests.get_user_id('pur@x.in'));
select set_config('t.v', public.upsert_vendor(current_setting('t.f')::uuid,
  '{"name":"Shree Traders","credit_days":30,"rating":4,"state_code":"27","contact_name":"Mr Shah"}')::text, true);
select is((select credit_days || '/' || rating || '/' || contact_name from public.vendors where id = current_setting('t.v')::uuid),
  '30/4/Mr Shah', 'vendor master round-trips');
select throws_ok(format($$ select public.set_vendor_bank(%L, '{"ifsc":"HDFC0001234"}') $$, current_setting('t.v')),
  'P0001', 'not_authorized', 'purchase manager cannot set bank details');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select public.set_vendor_bank(current_setting('t.v')::uuid, '{"bank_name":"HDFC","account_no":"001","ifsc":"hdfc0001234"}');
select is((select ifsc from public.vendor_bank_details where vendor_id = current_setting('t.v')::uuid), 'HDFC0001234', 'IFSC stored uppercase');
select throws_ok(format($$ select public.set_vendor_bank(%L, '{"ifsc":"HDFC1234"}') $$, current_setting('t.v')),
  'P0001', 'invalid_input', 'bad IFSC refused');

select * from finish();
rollback;
