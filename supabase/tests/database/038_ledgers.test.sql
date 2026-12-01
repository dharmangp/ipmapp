-- Ledgers for vendors, workers, contractors, clients and projects: an opening row, then dated entries.
begin;
select plan(11);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('lab@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select tests.clear_authentication();
select set_config('t.mat', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'material'), true);

insert into public.vendors (id, firm_id, name) values ('00000000-0000-0000-0000-0000000000f1', current_setting('t.f')::uuid, 'Shree Traders');
insert into public.purchase_bills (id, firm_id, vendor_id, project_id, cost_head_id, bill_no, bill_date, due_date, bill_type, total_paise) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000f1', current_setting('t.p')::uuid,
   current_setting('t.mat')::uuid, 'A-17', '2026-11-10', '2026-12-10', 'gst', 1522200);
insert into public.payments (firm_id, party, vendor_id, kind, status, amount_paise, paid_on, mode, reference) values
  (current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1', 'vendor_bill', 'confirmed', 1000000, '2026-11-15', 'upi', 'UTR1'),
  (current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1', 'vendor_advance', 'pending', 500000, null, null, null);
insert into public.sales_invoices (id, firm_id, kind, status, project_id, number, fy, issue_date, client_name, place_of_supply, total_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'tax_invoice', 'issued', current_setting('t.p')::uuid,
   'INV/2026-27/0001', '2026-27', '2026-11-20', 'Mr Sharma', '27', 47200000);
insert into public.client_receipts (id, firm_id, project_id, number, fy, received_on, amount_paise, mode) values
  ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'RC/2026-27/0001', '2026-27',
   '2026-11-25', 20000000, 'bank');
insert into public.workers (id, firm_id, user_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000e1', current_setting('t.f')::uuid, tests.get_user_id('lab@x.in'), 'Ramesh', 'daily', 70000);
insert into public.attendance_days (firm_id, worker_id, project_id, date, day_type) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000e1', current_setting('t.p')::uuid, '2026-11-02', 'present'),
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000e1', current_setting('t.p')::uuid, '2026-11-03', 'present'),
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000e1', current_setting('t.p')::uuid, '2026-11-04', 'absent');

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is((select sum(credit_paise) - sum(debit_paise) from public.ledger(current_setting('t.f')::uuid, 'vendor',
  '00000000-0000-0000-0000-0000000000f1', '2026-11-01', '2026-11-30')), 522200::numeric, 'vendor: bill − paid');
select is((select count(*)::int from public.ledger(current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1',
  '2026-11-01', '2026-11-30')), 3, 'opening row, bill, payment (the unpaid advance is not in the ledger)');
select is((select description || ':' || credit_paise from public.ledger(current_setting('t.f')::uuid, 'vendor',
  '00000000-0000-0000-0000-0000000000f1', '2026-11-12', '2026-11-30') limit 1), 'Opening balance:1522200', 'opening carries the earlier bill');
select is((select ref from public.ledger(current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1',
  '2026-11-01', '2026-11-30') where credit_paise > 0), 'A-17', 'bill row refers to the bill number');
select is((select sum(debit_paise) || '/' || sum(credit_paise) from public.ledger(current_setting('t.f')::uuid, 'client',
  current_setting('t.p')::uuid, '2026-11-01', '2026-11-30')), '47200000/20000000', 'client: invoice debit, receipt credit');
select is((select count(*)::int from public.ledger(current_setting('t.f')::uuid, 'worker', '00000000-0000-0000-0000-0000000000e1',
  '2026-11-01', '2026-11-30') where credit_paise = 70000), 2, 'worker: two paid days');
select is((select sum(debit_paise) from public.ledger(current_setting('t.f')::uuid, 'project', current_setting('t.p')::uuid,
  '2026-11-01', '2026-11-30')), 1662200::numeric, 'project spend: bill + two days');
select throws_ok(format($$ select * from public.ledger(%L, 'foo', %L, '2026-11-01', '2026-11-30') $$, current_setting('t.f'), current_setting('t.p')),
  'P0001', 'invalid_input', 'unknown kind');

select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select is((select count(*)::int from public.ledger(current_setting('t.f')::uuid, 'worker', '00000000-0000-0000-0000-0000000000e1',
  '2026-11-01', '2026-11-30')), 3, 'a worker reads their own ledger');
select throws_ok(format($$ select * from public.ledger(%L, 'vendor', '00000000-0000-0000-0000-0000000000f1', '2026-11-01', '2026-11-30') $$,
  current_setting('t.f')), 'P0001', 'not_authorized', 'a worker cannot read a vendor ledger');
select throws_ok(format($$ select * from public.ledger(%L, 'client', %L, '2026-11-01', '2026-11-30') $$, current_setting('t.f'), current_setting('t.p')),
  'P0001', 'not_authorized', 'a worker cannot read a client ledger');

select * from finish();
rollback;
