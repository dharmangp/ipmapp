-- Tally vouchers: every voucher balances; GST splits by vendor state; sales, credit notes, payments (bank vs cash),
-- receipts and the wages journal; ledger mapping; the export log stops double exports; firm isolation; rights.
begin;
select plan(17);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('g@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.authenticate_as(tests.get_user_id('g@x.in'));
select set_config('t.g', public.create_firm('Firm G', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever', state_code = '27' where id in (current_setting('t.f')::uuid, current_setting('t.g')::uuid);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  '{"start_date":"2026-11-01","client_name":"Mr Sharma"}')::text, true);
select tests.clear_authentication();
select set_config('t.mat', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'material'), true);
select set_config('t.site', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and name = 'Site expenses'), true);

insert into public.vendors (id, firm_id, name) values
  ('00000000-0000-0000-0000-0000000000f1', current_setting('t.f')::uuid, 'Shree Traders'),
  ('00000000-0000-0000-0000-0000000000f2', current_setting('t.f')::uuid, 'Bangalore Ply'),
  ('00000000-0000-0000-0000-0000000000f9', current_setting('t.g')::uuid, 'Other Firm Vendor');
insert into public.workers (id, firm_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'Ramesh', 'daily', 70000);
insert into public.purchase_bills (id, firm_id, vendor_id, cost_head_id, bill_no, bill_date, due_date, bill_type, vendor_gstin,
                                   taxable_paise, gst_paise, total_paise) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000f1', current_setting('t.mat')::uuid,
   'A-17', '2026-11-10', '2026-12-10', 'gst', '27AAPFU0939F1ZV', 1000001, 180001, 1180002),
  ('00000000-0000-0000-0000-0000000000b2', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000f2', current_setting('t.mat')::uuid,
   'BP-9', '2026-11-12', '2026-12-12', 'gst', '29ABCDE1234F1Z5', 500000, 90000, 590000),
  ('00000000-0000-0000-0000-0000000000b9', current_setting('t.g')::uuid, '00000000-0000-0000-0000-0000000000f9',
   (select id from public.cost_heads where firm_id = current_setting('t.g')::uuid limit 1), 'X-1', '2026-11-12', '2026-12-12', 'non_gst', null, 100, 0, 100);
insert into public.sales_invoices (id, firm_id, kind, status, project_id, number, fy, issue_date, client_name, place_of_supply,
                                   taxable_paise, cgst_paise, sgst_paise, total_paise) values
  ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, 'tax_invoice', 'issued', current_setting('t.p')::uuid, 'INV/2026-27/0001',
   '2026-27', '2026-11-15', 'Mr Sharma', '27', 10000000, 900000, 900000, 11800000);
insert into public.sales_invoices (id, firm_id, kind, status, project_id, number, fy, issue_date, client_name, place_of_supply,
                                   taxable_paise, cgst_paise, sgst_paise, total_paise, original_invoice_id) values
  ('00000000-0000-0000-0000-0000000000c2', current_setting('t.f')::uuid, 'credit_note', 'issued', current_setting('t.p')::uuid, 'CN/2026-27/0001',
   '2026-27', '2026-11-20', 'Mr Sharma', '27', 100000, 9000, 9000, 118000, '00000000-0000-0000-0000-0000000000c1');
insert into public.client_receipts (id, firm_id, project_id, number, fy, received_on, amount_paise, mode, reference) values
  (gen_random_uuid(), current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'RC-1', '2026-27', '2026-11-21', 5000000, 'bank', 'NEFT 1');
insert into public.payments (firm_id, party, vendor_id, kind, status, amount_paise, paid_on, mode, reference) values
  (current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1', 'vendor_bill', 'confirmed', 1000000, '2026-11-25', 'upi', 'UTR1');
insert into public.payments (firm_id, party, worker_id, kind, status, amount_paise, paid_on, mode) values
  (current_setting('t.f')::uuid, 'worker', '00000000-0000-0000-0000-0000000000a1', 'wage', 'confirmed', 70000, '2026-11-26', 'cash');
insert into public.expenses (id, firm_id, project_id, cost_head_id, amount_paise, spent_on, description, status, petty_cash) values
  (gen_random_uuid(), current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_setting('t.site')::uuid, 150000, '2026-11-27', 'Tea', 'approved', true);
insert into public.salary_sheets (id, firm_id, month, status) values ('00000000-0000-0000-0000-0000000000d1', current_setting('t.f')::uuid, '2026-11-01', 'paid');
insert into public.salary_sheet_lines (firm_id, sheet_id, worker_id, gross_paise, ot_paise, deductions_paise, advance_recovered_paise, net_paise) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000a1', 2100000, 100000, 50000, 200000, 1950000);

create function pg_temp.v(t public.tally_voucher_type, inc boolean default false) returns jsonb language sql as
$$ select public.tally_vouchers(current_setting('t.f')::uuid, t, '2026-11-01', '2026-11-30', inc) $$;
grant execute on function pg_temp.v(public.tally_voucher_type, boolean) to authenticated;
create function pg_temp.amt(t public.tally_voucher_type, num text, led text) returns bigint language sql as
$$ select sum((e ->> 'amount_paise')::bigint)::bigint from jsonb_array_elements(pg_temp.v(t) -> 'vouchers') x, jsonb_array_elements(x -> 'entries') e
   where x ->> 'number' = num and e ->> 'ledger' = led $$;
grant execute on function pg_temp.amt(public.tally_voucher_type, text, text) to authenticated;

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select ok((select bool_and(s = 0) from (
  select (select sum((e ->> 'amount_paise')::bigint) from jsonb_array_elements(x -> 'entries') e) s
  from unnest(enum_range(null::public.tally_voucher_type)) t, jsonb_array_elements(pg_temp.v(t) -> 'vouchers') x) q)
  and (select count(*) from unnest(enum_range(null::public.tally_voucher_type)) t, jsonb_array_elements(pg_temp.v(t) -> 'vouchers') x) = 9,
  'nine vouchers across the five types, each balancing to 0');
select is(pg_temp.amt('purchase', 'A-17', 'Input CGST') || ' ' || pg_temp.amt('purchase', 'A-17', 'Input SGST') || ' ' || pg_temp.amt('purchase', 'A-17', 'Shree Traders'),
  '90000 90001 -1180002', 'same-state purchase: CGST + SGST (odd paise to SGST), vendor credited');
select is(pg_temp.amt('purchase', 'BP-9', 'Input IGST'), 90000::bigint, 'other-state purchase: IGST');
select is(pg_temp.amt('purchase', 'A-17', 'Material'), 1000001::bigint, 'the cost head is debited with the taxable value');
select is(pg_temp.amt('sales', 'INV/2026-27/0001', 'Mr Sharma (Sharma Residence)') || ' ' || pg_temp.amt('sales', 'INV/2026-27/0001', 'Sales')
          || ' ' || pg_temp.amt('sales', 'INV/2026-27/0001', 'Output CGST'), '11800000 -10000000 -900000', 'sales invoice');
select is(pg_temp.amt('sales', 'CN/2026-27/0001', 'Mr Sharma (Sharma Residence)'), -118000::bigint, 'a credit note is the reverse');
select is(pg_temp.amt('payment', 'UTR1', 'Bank') || ' ' || pg_temp.amt('payment', 'UTR1', 'Shree Traders'), '-1000000 1000000', 'UPI payment: Dr vendor, Cr Bank');
select is((select sum((e ->> 'amount_paise')::bigint)::bigint from jsonb_array_elements(pg_temp.v('payment') -> 'vouchers') x, jsonb_array_elements(x -> 'entries') e
           where e ->> 'ledger' = 'Cash'), -220000::bigint, 'cash wage and petty-cash expense credit Cash');
select is(pg_temp.amt('receipt', 'RC-1', 'Bank'), 5000000::bigint, 'receipt: Dr Bank');
select is((select string_agg((e ->> 'ledger') || '=' || (e ->> 'amount_paise'), ', ' order by (e ->> 'amount_paise')::bigint desc)
           from jsonb_array_elements(pg_temp.v('journal') -> 'vouchers') x, jsonb_array_elements(x -> 'entries') e),
  'Wages=2200000, Salary deductions=-50000, Ramesh=-2150000', 'wages journal (advance recovery settles the worker''s own ledger)');
select ok(not (pg_temp.v('purchase')::text like '%Other Firm Vendor%'), 'another firm''s bill never appears');

-- Mapping and unmapped
select public.set_tally_ledger(current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1', 'Shree Traders (Creditor)');
select is(pg_temp.amt('purchase', 'A-17', 'Shree Traders (Creditor)'), -1180002::bigint, 'a mapped ledger name is used');
select ok(exists (select 1 from jsonb_array_elements(pg_temp.v('purchase') -> 'unmapped') u where u ->> 'name' = 'Bangalore Ply')
      and not exists (select 1 from jsonb_array_elements(pg_temp.v('purchase') -> 'unmapped') u where u ->> 'name' like 'Shree%'),
  'unmapped lists the vendor without a mapping');

-- Export log
select public.record_tally_export(current_setting('t.f')::uuid, 'purchase', '2026-11-01', '2026-11-30',
  (select jsonb_agg(jsonb_build_object('source_table', x ->> 'source_table', 'source_id', x ->> 'source_id')) from jsonb_array_elements(pg_temp.v('purchase') -> 'vouchers') x));
select is(jsonb_array_length(pg_temp.v('purchase') -> 'vouchers'), 0, 'exported vouchers are left out next time');
select is(jsonb_array_length(pg_temp.v('purchase', true) -> 'vouchers'), 2, 'unless asked to include them');
select is(public.record_tally_export(current_setting('t.f')::uuid, 'purchase', '2026-11-01', '2026-11-30',
  (select jsonb_agg(jsonb_build_object('source_table', x ->> 'source_table', 'source_id', x ->> 'source_id')) from jsonb_array_elements(pg_temp.v('purchase', true) -> 'vouchers') x))
  ->> 'skipped', '2', 'a second export logs nothing new');

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.tally_vouchers(%L, 'purchase', '2026-11-01', '2026-11-30', false) $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'the PM cannot export');

select * from finish();
rollback;
