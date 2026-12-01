-- Client billing: milestones (locked once invoiced), receipts allocated to invoices, balance due,
-- cancelled receipts, overdue invoices.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pm@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever', gstin = '27AAPFU0939F1ZV', state_code = '27', address = 'Andheri, Mumbai'
where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  '{"start_date":"2026-04-01","client_name":"Mr Sharma"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('pm@x.in')]);

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.set_billing_milestones(current_setting('t.p')::uuid,
  '[{"name":"Advance 40%","amount_paise":40000000},{"name":"Carpentry","amount_paise":60000000}]');
select tests.clear_authentication();
select set_config('t.m1', (select id::text from public.billing_milestones where name = 'Advance 40%'), true);
select set_config('t.m2', (select id::text from public.billing_milestones where name = 'Carpentry'), true);

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.i', public.save_invoice_draft(jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'tax_invoice',
  'lines', jsonb_build_array(jsonb_build_object('description', 'Advance 40%', 'qty', 1, 'rate_paise', 40000000, 'gst_rate', 18,
     'milestone_id', current_setting('t.m1')))))::text, true);
select public.issue_invoice(current_setting('t.i')::uuid, '2026-11-20');
select is((public.client_summary(current_setting('t.p')::uuid) ->> 'invoiced_paise')::bigint, 47200000::bigint, 'invoiced incl. GST');
select is((public.client_summary(current_setting('t.p')::uuid) ->> 'contract_paise')::bigint, 100000000::bigint, 'contract = Σ milestones');

select set_config('t.r1', public.record_receipt(jsonb_build_object('id', '00000000-0000-0000-0000-0000000000c1',
  'project_id', current_setting('t.p'), 'received_on', '2026-11-25', 'amount_paise', 20000000, 'mode', 'bank', 'reference', 'NEFT 991',
  'allocations', jsonb_build_object(current_setting('t.i'), 20000000)))::text, true);
select is((select number from public.client_receipts where id = current_setting('t.r1')::uuid), 'RC/2026-27/0001', 'receipt numbered');
select is((public.client_summary(current_setting('t.p')::uuid) ->> 'balance_due_paise')::bigint, 27200000::bigint, 'balance due');
select throws_ok(format($$ select public.record_receipt(%L) $$, jsonb_build_object('id', '00000000-0000-0000-0000-0000000000c2',
  'project_id', current_setting('t.p'), 'received_on', '2026-11-26', 'amount_paise', 30000000, 'mode', 'bank',
  'allocations', jsonb_build_object(current_setting('t.i'), 30000000))), 'P0001', 'over_allocated', 'cannot allocate past the balance');
select throws_ok(format($$ select public.record_receipt(%L) $$, jsonb_build_object('id', '00000000-0000-0000-0000-0000000000c3',
  'project_id', current_setting('t.p'), 'received_on', '2026-11-26', 'amount_paise', 1000, 'mode', 'bank',
  'allocations', jsonb_build_object(current_setting('t.i'), 2000))), 'P0001', 'over_allocated', 'allocations above the receipt amount');

select public.cancel_receipt(current_setting('t.r1')::uuid, 'Cheque bounced');
select is((public.client_summary(current_setting('t.p')::uuid) ->> 'balance_due_paise')::bigint, 47200000::bigint,
  'a cancelled receipt stops counting');

-- Milestones lock once invoiced.
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.set_billing_milestones(%L, %L) $$, current_setting('t.p'),
  jsonb_build_array(jsonb_build_object('id', current_setting('t.m2'), 'name', 'Carpentry', 'amount_paise', 60000000))),
  'P0001', 'invoice_locked', 'an invoiced milestone cannot be removed');
select throws_ok(format($$ select public.set_billing_milestones(%L, %L) $$, current_setting('t.p'), jsonb_build_array(
  jsonb_build_object('id', current_setting('t.m1'), 'name', 'Advance 40%', 'amount_paise', 1),
  jsonb_build_object('id', current_setting('t.m2'), 'name', 'Carpentry', 'amount_paise', 60000000))),
  'P0001', 'invoice_locked', 'an invoiced milestone cannot be changed');

-- Overdue, then paid in full.
select tests.clear_authentication();
update public.sales_invoices set due_date = '2026-11-21' where id = current_setting('t.i')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is(public.money_alerts(current_setting('t.f')::uuid) ->> 'invoices_overdue', '1', 'overdue invoice counted');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select public.record_receipt(jsonb_build_object('id', '00000000-0000-0000-0000-0000000000c4',
  'project_id', current_setting('t.p'), 'received_on', '2026-11-27', 'amount_paise', 47200000, 'mode', 'upi',
  'allocations', jsonb_build_object(current_setting('t.i'), 47200000)));
select is((select m ->> 'paid' from jsonb_array_elements(public.client_summary(current_setting('t.p')::uuid) -> 'milestones') m
           where m ->> 'id' = current_setting('t.m1')), 'true', 'milestone paid once its invoice is covered');
select is((select number from public.client_receipts where id = '00000000-0000-0000-0000-0000000000c4'), 'RC/2026-27/0002',
  'next receipt number');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.client_summary(%L) $$, current_setting('t.p')), 'P0001', 'not_authorized',
  'project manager without money.view cannot read the client balance');

select * from finish();
rollback;
