-- Money visibility: accounts see bills, invoices and bank details; a site engineer sees only their own
-- expenses; another firm sees nothing. Cost heads are seeded for every firm; financial-year labels.
begin;
select plan(16);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('b@g.in');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select set_config('t.g', public.create_firm('Firm G', null)::text, true);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in'), tests.get_user_id('pm@x.in')]);
select set_config('t.v', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Shree Traders"}')::text, true);

select tests.clear_authentication();
select set_config('t.h', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and name = 'Site expenses'), true);
insert into public.expenses (id, firm_id, project_id, cost_head_id, amount_paise, spent_on, description, submitted_by) values
  ('00000000-0000-0000-0000-0000000000e1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.h')::uuid, 60000, current_date, 'Tea', tests.get_user_id('se@x.in')),
  ('00000000-0000-0000-0000-0000000000e2', current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.h')::uuid, 90000, current_date, 'Taxi', tests.get_user_id('pm@x.in'));
insert into public.purchase_bills (id, firm_id, vendor_id, project_id, cost_head_id, bill_no, bill_date, due_date, bill_type, total_paise) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, current_setting('t.v')::uuid, current_setting('t.p')::uuid,
   current_setting('t.h')::uuid, 'A-1', current_date, current_date, 'gst', 100000);
insert into public.sales_invoices (firm_id, project_id, client_name, place_of_supply) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Mr Sharma', '27');
insert into public.vendor_bank_details (vendor_id, firm_id, account_no) values (current_setting('t.v')::uuid, current_setting('t.f')::uuid, '1234');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is((select count(*)::int from public.purchase_bills) + (select count(*)::int from public.sales_invoices)
        + (select count(*)::int from public.vendor_bank_details), 3, 'admin sees bill, invoice and bank details');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is((select count(*)::int from public.purchase_bills) + (select count(*)::int from public.sales_invoices)
        + (select count(*)::int from public.vendor_bank_details), 3, 'accountant sees bill, invoice and bank details');
select is((select count(*)::int from public.expenses), 2, 'accountant sees every expense');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select array_agg(id::text) from public.expenses), array['00000000-0000-0000-0000-0000000000e1'], 'site engineer sees only their own expense');
select is((select count(*)::int from public.purchase_bills) + (select count(*)::int from public.sales_invoices)
        + (select count(*)::int from public.vendor_bank_details), 0, 'site engineer sees no bills, invoices or bank details');
select is((select count(*)::int from public.cost_heads), 8, 'site engineer reads the cost heads');

select tests.authenticate_as(tests.get_user_id('b@g.in'));
select is((select count(*)::int from public.expenses) + (select count(*)::int from public.purchase_bills)
        + (select count(*)::int from public.sales_invoices) + (select count(*)::int from public.vendor_bank_details), 0,
  'another firm sees nothing');
select is((select count(*)::int from public.cost_heads), 8, 'another firm sees only its own 8 cost heads');

select tests.clear_authentication();
select is((select count(*)::int from public.cost_heads where firm_id = current_setting('t.g')::uuid), 8, 'a new firm has 8 cost heads');
select is((select count(*)::int from public.cost_heads where firm_id = current_setting('t.g')::uuid and system_key is not null), 3,
  'three of them carry a system key');
select is(public.fy_of('2027-03-31'), '2026-27', 'FY of 31 March');
select is(public.fy_of('2027-04-01'), '2027-28', 'FY of 1 April');

-- Storage: an expense slip is written before the expense exists; nobody reads it until it does.
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select ok(public.can_access_project_file(current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000e9/0.jpg', 'write'),
  'site engineer can write a slip for a new expense');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select ok(not public.can_access_project_file(current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000e9/0.jpg', 'read'),
  'nobody reads a slip before its expense exists');
select ok(not public.can_access_project_file(current_setting('t.f') || '/expenses/00000000-0000-0000-0000-0000000000e1/0.jpg', 'write'),
  'another person cannot write to someone else''s expense');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select ok(not public.can_write_firm_public(current_setting('t.f') || '/logo.png'), 'another firm cannot write this firm''s logo');

select * from finish();
rollback;
