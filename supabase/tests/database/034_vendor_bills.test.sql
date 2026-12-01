-- Purchase bills against POs (rate check, GST, due date), vendor payments with allocations through the
-- verification flow, the payment queue, ageing, settlement locks and GST purchases with no bill.
begin;
select plan(19);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se@x.in');
select tests.create_user('rider@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'rider@x.in', null, '{rider}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in')]);

select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.cem', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Cement OPC 53","unit":"bag"}')::text, true);
select set_config('t.tmt', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"TMT 12mm","unit":"kg"}')::text, true);
select set_config('t.va', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Shree Traders","credit_days":30,"gstin":"27AAPFU0939F1ZV"}')::text, true);
select set_config('t.vb', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Steel House"}')::text, true);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.r1', public.create_material_request(current_setting('t.f')::uuid, jsonb_build_object('project_id', current_setting('t.p')),
  'standard', 'normal', jsonb_build_array(
    jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 30, 'rate_paise', 42000),
    jsonb_build_object('item_id', current_setting('t.tmt'), 'qty', 200, 'rate_paise', 6800)), null)::text, true);
select public.submit_request(current_setting('t.r1')::uuid);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.approve_request(current_setting('t.r1')::uuid);
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select public.assign_purchase(current_setting('t.r1')::uuid, tests.get_user_id('rider@x.in'),
  (select jsonb_object_agg(id::text, case when item_id = current_setting('t.cem')::uuid then current_setting('t.va') else current_setting('t.vb') end)
   from public.material_request_lines where request_id = current_setting('t.r1')::uuid));
select tests.clear_authentication();
select set_config('t.dmap', (select jsonb_object_agg(id::text, jsonb_build_object('delivered_qty', qty)) from public.material_request_lines
   where request_id = current_setting('t.r1')::uuid)::text, true);
select tests.authenticate_as(tests.get_user_id('rider@x.in'));
select public.record_delivery(current_setting('t.r1')::uuid, current_setting('t.dmap')::jsonb);
select tests.clear_authentication();
select set_config('t.po1', id::text, true) from public.purchase_orders where vendor_id = current_setting('t.va')::uuid;
select set_config('t.pol1', l.id::text, true) from public.purchase_order_lines l where l.po_id = current_setting('t.po1')::uuid;
select set_config('t.mat', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and system_key = 'material'), true);
select set_config('t.today', public.ist_date(now())::text, true);

create temp table bill_input on commit drop as
select jsonb_build_object('id', '00000000-0000-0000-0000-0000000000b1', 'vendor_id', current_setting('t.va'), 'po_id', current_setting('t.po1'),
  'cost_head_id', current_setting('t.mat'), 'bill_no', 'A-17', 'bill_date', current_setting('t.today'), 'bill_type', 'gst',
  'lines', jsonb_build_array(jsonb_build_object('po_line_id', current_setting('t.pol1'), 'description', 'Cement OPC 53',
     'qty', 30, 'rate_paise', 43000, 'gst_rate', 18))) as j;
grant select on bill_input to authenticated;

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is(public.record_purchase_bill((select j from bill_input))::text, '00000000-0000-0000-0000-0000000000b1', 'accountant records the bill');
select is((select taxable_paise || '/' || gst_paise || '/' || total_paise from public.purchase_bills where bill_no = 'A-17'),
  '1290000/232200/1522200', 'taxable, GST and total');
select ok((select rate_mismatch from public.purchase_bills where bill_no = 'A-17'), 'bill rate differs from the PO rate');
select is((select due_date - bill_date from public.purchase_bills where bill_no = 'A-17'), 30, 'due after the vendor''s credit days');
select is((select project_id::text from public.purchase_bills where bill_no = 'A-17'), current_setting('t.p'), 'project comes from the PO');
select throws_ok(format($$ select public.record_purchase_bill(%L) $$,
  (select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000b2', 'bill_no', 'a-17') from bill_input)),
  'P0001', 'duplicate_bill', 'same vendor bill number refused');
select throws_ok(format($$ select public.record_purchase_bill(%L) $$,
  (select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000b2', 'bill_no', 'A-18',
     'lines', jsonb_build_array(jsonb_build_object('description', 'x', 'qty', 1, 'rate_paise', 1, 'gst_rate', 7))) from bill_input)),
  'P0001', 'invalid_input', 'a GST rate outside the list is refused');

-- Pay ₹10,000 against it.
select set_config('t.pay1', public.create_vendor_payment(current_setting('t.va')::uuid, 1000000,
  jsonb_build_object('00000000-0000-0000-0000-0000000000b1', 1000000), current_setting('t.p')::uuid, null)::text, true);
select tests.clear_authentication();
select is(public.bill_outstanding('00000000-0000-0000-0000-0000000000b1'), 522200::bigint, 'outstanding after allocation');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select throws_ok(format($$ select public.create_vendor_payment(%L, 600000, %L, null, null) $$, current_setting('t.va'),
  jsonb_build_object('00000000-0000-0000-0000-0000000000b1', 600000)), 'P0001', 'over_allocated', 'cannot allocate more than outstanding');
select public.mark_payment_paid(current_setting('t.pay1')::uuid, current_setting('t.today')::date, 'upi', 'UTR123');
select throws_ok(format($$ select public.confirm_payment(%L) $$, current_setting('t.pay1')),
  'P0001', 'not_authorized', 'the accountant cannot confirm their own payment');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.confirm_payment(current_setting('t.pay1')::uuid);
select is((select status::text from public.payments where id = current_setting('t.pay1')::uuid), 'confirmed', 'admin confirms');

-- A rejected payment frees its allocation.
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.pay2', public.create_vendor_payment(current_setting('t.va')::uuid, 100000,
  jsonb_build_object('00000000-0000-0000-0000-0000000000b1', 100000), null, null)::text, true);
select public.reject_payment(current_setting('t.pay2')::uuid, 'Wrong vendor');
select tests.clear_authentication();
select is(public.bill_outstanding('00000000-0000-0000-0000-0000000000b1'), 522200::bigint, 'a rejected payment frees its allocation');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));

select is((select outstanding_paise from public.vendor_payment_queue(current_setting('t.f')::uuid) where bill_no = 'A-17'), 522200::bigint,
  'the bill is in the payment queue');

-- Ageing: the bill falls due 15 days ago.
select tests.clear_authentication();
update public.purchase_bills set bill_date = current_setting('t.today')::date - 45, due_date = current_setting('t.today')::date - 15
where bill_no = 'A-17';
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select public.create_vendor_payment(current_setting('t.va')::uuid, 500000, '{}', null, 'Advance');
select is((select d1_30 || '/' || advance_paise from public.vendor_ageing(current_setting('t.f')::uuid) where vendor_id = current_setting('t.va')::uuid),
  '522200/500000', 'overdue 1–30 days, with the advance');
select is((select outstanding_paise from public.list_vendors(current_setting('t.f')::uuid) where id = current_setting('t.va')::uuid),
  522200::bigint, 'vendor list shows the outstanding');

-- Settlement locks the period.
select public.settle_vendor(current_setting('t.va')::uuid, current_setting('t.today')::date, false, null);
select throws_ok(format($$ select public.record_purchase_bill(%L) $$,
  (select j || jsonb_build_object('id', '00000000-0000-0000-0000-0000000000b3', 'bill_no', 'A-19', 'po_id', null,
     'project_id', current_setting('t.p'), 'lines', jsonb_build_array(jsonb_build_object('description', 'Transport', 'qty', 1,
     'rate_paise', 100000, 'gst_rate', 18))) from bill_input)),
  'P0001', 'period_settled', 'a bill inside a settled period is refused');

-- GST purchases with no bill: PO-0002 (TMT) once its request says GST and was delivered 2 days ago.
select tests.clear_authentication();
update public.material_requests set bill_type = 'gst', delivered_at = now() - interval '2 days' where id = current_setting('t.r1')::uuid;
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select is((select array_agg(po_number) from public.missing_gst_bills(current_setting('t.f')::uuid)), array[2],
  'only the unbilled GST PO is flagged');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.payments where party = 'vendor'), 0, 'site engineer sees no vendor payments');
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select throws_ok(format($$ select public.create_vendor_payment(%L, 1, '{}', null, null) $$, current_setting('t.va')),
  'P0001', 'not_authorized', 'purchase manager cannot create vendor payments');

select * from finish();
rollback;
