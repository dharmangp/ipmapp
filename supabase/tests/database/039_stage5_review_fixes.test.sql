-- Stage 5 review fixes: partial vendor updates, cancelled bill numbers reusable, empty POs not nagged,
-- milestones billed once (tax invoices only, released when fully credited), firm snapshot on issue,
-- applying advances and receipts later, balance helpers not callable by clients.
begin;
select plan(16);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pu@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever', gstin = '27AAPFU0939F1ZV', state_code = '27', address = 'Andheri',
  bank_account = 'OLD-111' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-04-01"}')::text, true);
select public.set_billing_milestones(current_setting('t.p')::uuid,
  '[{"name":"M1","amount_paise":1000000},{"name":"M2","amount_paise":2000000},{"name":"M3","amount_paise":3000000}]');
select tests.clear_authentication();
select set_config('t.m1', (select id::text from public.billing_milestones where name = 'M1'), true);
select set_config('t.m2', (select id::text from public.billing_milestones where name = 'M2'), true);
select set_config('t.m3', (select id::text from public.billing_milestones where name = 'M3'), true);
select set_config('t.mat', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'material'), true);

-- Important 5: a partial vendor update keeps the other fields
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.v', public.upsert_vendor(current_setting('t.f')::uuid,
  '{"name":"Shree Traders","credit_days":30,"rating":4,"notes":"Reliable","active":false}')::text, true);
select public.upsert_vendor(current_setting('t.f')::uuid, jsonb_build_object('id', current_setting('t.v'), 'name', 'Shree Traders', 'phone', '9876543210'));
select is((select credit_days || '/' || rating || '/' || notes || '/' || active from public.vendors where id = current_setting('t.v')::uuid),
  '30/4/Reliable/false', 'a phone-only update keeps credit days, rating, notes and active');

-- Important 4: a cancelled bill's number can be entered again
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.b1', public.record_purchase_bill(jsonb_build_object('id', gen_random_uuid(), 'vendor_id', current_setting('t.v'),
  'project_id', current_setting('t.p'), 'cost_head_id', current_setting('t.mat'), 'bill_no', 'X-1', 'bill_date', '2026-11-20',
  'bill_type', 'non_gst', 'lines', '[{"description":"Transport","qty":1,"rate_paise":50000}]'::jsonb))::text, true);
select public.cancel_purchase_bill(current_setting('t.b1')::uuid, 'Wrong amount');
select lives_ok(format($$ select public.record_purchase_bill(%L) $$, jsonb_build_object('id', gen_random_uuid(), 'vendor_id', current_setting('t.v'),
  'project_id', current_setting('t.p'), 'cost_head_id', current_setting('t.mat'), 'bill_no', 'X-1', 'bill_date', '2026-11-20',
  'bill_type', 'non_gst', 'lines', '[{"description":"Transport","qty":1,"rate_paise":40000}]'::jsonb)), 'a cancelled bill number is reusable');

-- Important 7: a GST PO where nothing arrived is not "missing a bill"
select tests.clear_authentication();
insert into public.catalog_items (id, firm_id, name, unit) values ('00000000-0000-0000-0000-00000000c001', current_setting('t.f')::uuid, 'Tiles', 'box');
insert into public.material_requests (id, firm_id, number, project_id, status, bill_type, delivered_at) values
  ('00000000-0000-0000-0000-0000000000d1', current_setting('t.f')::uuid, 1, current_setting('t.p')::uuid, 'delivered_bill_pending', 'gst', now() - interval '2 days');
insert into public.material_request_lines (id, firm_id, request_id, position, item_id, qty, rate_paise, delivered_qty, unavailable) values
  ('00000000-0000-0000-0000-0000000000d2', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d1', 1, '00000000-0000-0000-0000-00000000c001', 10, 50000, 0, true);
insert into public.purchase_orders (id, firm_id, number, request_id, vendor_id, project_id, status) values
  ('00000000-0000-0000-0000-0000000000d3', current_setting('t.f')::uuid, 1, '00000000-0000-0000-0000-0000000000d1', current_setting('t.v')::uuid, current_setting('t.p')::uuid, 'received');
insert into public.purchase_order_lines (id, firm_id, po_id, request_line_id, item_id, qty, rate_paise) values
  ('00000000-0000-0000-0000-0000000000d4', current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d3', '00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-00000000c001', 10, 50000);
insert into public.goods_receipts (id, firm_id, number, po_id, received_on, has_variance) values
  ('00000000-0000-0000-0000-0000000000d5', current_setting('t.f')::uuid, 1, '00000000-0000-0000-0000-0000000000d3', current_date, true);
insert into public.goods_receipt_lines (firm_id, grn_id, po_line_id, ordered_qty, received_qty) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d5', '00000000-0000-0000-0000-0000000000d4', 10, 0);
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select is((select count(*)::int from public.missing_gst_bills(current_setting('t.f')::uuid)), 0, 'a PO with nothing received is not flagged');

-- Important 2: a milestone goes on one tax-invoice draft only
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.ia', public.save_invoice_draft(jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'tax_invoice',
  'lines', jsonb_build_array(jsonb_build_object('description', 'M1', 'qty', 1, 'rate_paise', 1000000, 'gst_rate', 18, 'milestone_id', current_setting('t.m1')))))::text, true);
select throws_ok(format($$ select public.save_invoice_draft(%L) $$, jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'tax_invoice',
  'lines', jsonb_build_array(jsonb_build_object('description', 'M1', 'qty', 1, 'rate_paise', 1000000, 'gst_rate', 18, 'milestone_id', current_setting('t.m1'))))),
  'P0001', 'invalid_input', 'the same milestone on a second tax-invoice draft is refused');
-- …and issue re-checks it (a line linked behind the draft check)
select set_config('t.ib', public.save_invoice_draft(jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'tax_invoice',
  'lines', '[{"description":"Other","qty":1,"rate_paise":1000,"gst_rate":18}]'::jsonb))::text, true);
select public.issue_invoice(current_setting('t.ia')::uuid, '2026-11-20');
select tests.clear_authentication();
update public.sales_invoice_lines set milestone_id = current_setting('t.m1')::uuid where invoice_id = current_setting('t.ib')::uuid;
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select throws_ok(format($$ select public.issue_invoice(%L, '2026-11-21') $$, current_setting('t.ib')),
  'P0001', 'invalid_input', 'issue refuses a milestone already billed');

-- Important 3: a proforma does not mark its milestone invoiced; a tax invoice for it still works
select set_config('t.pi', public.save_invoice_draft(jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'proforma',
  'lines', jsonb_build_array(jsonb_build_object('description', 'M2', 'qty', 1, 'rate_paise', 2000000, 'gst_rate', 18, 'milestone_id', current_setting('t.m2')))))::text, true);
select public.issue_invoice(current_setting('t.pi')::uuid, '2026-11-20');
select is((select invoice_id from public.billing_milestones where id = current_setting('t.m2')::uuid), null, 'a proforma leaves the milestone open');
select lives_ok(format($$ select public.issue_invoice(public.save_invoice_draft(%L), '2026-11-22') $$,
  jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'tax_invoice', 'lines', jsonb_build_array(jsonb_build_object(
    'description', 'M2', 'qty', 1, 'rate_paise', 2000000, 'gst_rate', 18, 'milestone_id', current_setting('t.m2'))))),
  'the tax invoice for a proforma''d milestone issues');
-- …and a fully credited invoice releases its milestone
select set_config('t.i3', public.save_invoice_draft(jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'tax_invoice',
  'lines', jsonb_build_array(jsonb_build_object('description', 'M3', 'qty', 1, 'rate_paise', 3000000, 'gst_rate', 18, 'milestone_id', current_setting('t.m3')))))::text, true);
select public.issue_invoice(current_setting('t.i3')::uuid, '2026-11-22');
select public.issue_invoice(public.save_invoice_draft(jsonb_build_object('project_id', current_setting('t.p'), 'kind', 'credit_note',
  'original_invoice_id', current_setting('t.i3'), 'lines', '[{"description":"Reversal","qty":1,"rate_paise":3000000,"gst_rate":18}]'::jsonb)), '2026-11-23');
select is((select invoice_id from public.billing_milestones where id = current_setting('t.m3')::uuid), null, 'a fully credited invoice releases its milestone');
select is((select m ->> 'paid' from jsonb_array_elements(public.client_summary(current_setting('t.p')::uuid) -> 'milestones') m
           where m ->> 'id' = current_setting('t.m3')), 'false', 'a released milestone is not paid');

-- Important 8: issued invoices keep the firm details of the day they were issued
select tests.clear_authentication();
update public.firms set bank_account = 'NEW-999' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is(public.get_invoice(current_setting('t.ia')::uuid) -> 'firm' ->> 'bank_account', 'OLD-111', 'issued invoice keeps its firm snapshot');

-- Important 9: an advance and an unallocated receipt can be applied later
select set_config('t.adv', public.create_vendor_payment(current_setting('t.v')::uuid, 500000, '{}', null, 'Advance')::text, true);
select set_config('t.b2', public.record_purchase_bill(jsonb_build_object('id', gen_random_uuid(), 'vendor_id', current_setting('t.v'),
  'project_id', current_setting('t.p'), 'cost_head_id', current_setting('t.mat'), 'bill_no', 'X-2', 'bill_date', '2026-11-24',
  'bill_type', 'non_gst', 'lines', '[{"description":"Sand","qty":1,"rate_paise":400000}]'::jsonb))::text, true);
select throws_ok(format($$ select public.allocate_vendor_advance(%L, %L) $$, current_setting('t.adv'), jsonb_build_object(current_setting('t.b2'), 450000)),
  'P0001', 'over_allocated', 'cannot apply more than the bill owes');
select public.allocate_vendor_advance(current_setting('t.adv')::uuid, jsonb_build_object(current_setting('t.b2'), 400000));
select is((select count(*)::int from public.vendor_payment_queue(current_setting('t.f')::uuid) where bill_no = 'X-2'), 0, 'the advance clears the bill');
select set_config('t.rc', public.record_receipt(jsonb_build_object('id', gen_random_uuid(), 'project_id', current_setting('t.p'),
  'received_on', '2026-11-25', 'amount_paise', 500000, 'mode', 'bank', 'allocations', '{}'::jsonb))::text, true);
select throws_ok(format($$ select public.allocate_receipt(%L, %L) $$, current_setting('t.rc'), jsonb_build_object(current_setting('t.ia'), 600000)),
  'P0001', 'over_allocated', 'cannot apply more than the receipt has left');
select public.allocate_receipt(current_setting('t.rc')::uuid, jsonb_build_object(current_setting('t.ia'), 500000));
select is((select (i ->> 'balance_paise')::bigint from public.list_invoices(current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'all') i
           where i ->> 'id' = current_setting('t.ia')), 680000::bigint, 'the receipt reduces the invoice balance');

-- Minor 3 promoted: balance helpers are internal
select ok(not has_function_privilege('authenticated', 'public.bill_outstanding(uuid)', 'execute'), 'bill_outstanding is internal');
select ok(not has_function_privilege('authenticated', 'public.invoice_balance(uuid)', 'execute'), 'invoice_balance is internal');

select * from finish();
rollback;
