-- Purchase orders are made when a request is bought (one per vendor); a GRN is made at delivery (one per
-- PO) and flags quantity variances. Cancelling a request cancels its open POs.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se@x.in');
select tests.create_user('rider@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'rider@x.in', null, '{rider}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in')]);
select set_config('t.loc', jsonb_build_object('project_id', current_setting('t.p'))::text, true);

select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.cem', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Cement OPC 53","unit":"bag"}')::text, true);
select set_config('t.tmt', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"TMT 12mm","unit":"kg"}')::text, true);
select set_config('t.sand', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Sand","unit":"brass"}')::text, true);
select set_config('t.va', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Shree Traders"}')::text, true);
select set_config('t.vb', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Steel House"}')::text, true);

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.r1', public.create_material_request(current_setting('t.f')::uuid, current_setting('t.loc')::jsonb,
  'standard', 'normal', jsonb_build_array(
    jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 50, 'rate_paise', 42000),
    jsonb_build_object('item_id', current_setting('t.tmt'), 'qty', 200, 'rate_paise', 6800),
    jsonb_build_object('item_id', current_setting('t.sand'), 'qty', 2, 'rate_paise', 300000)), null)::text, true);
select set_config('t.l_cem', id::text, true) from public.material_request_lines where request_id = current_setting('t.r1')::uuid and item_id = current_setting('t.cem')::uuid;
select set_config('t.l_tmt', id::text, true) from public.material_request_lines where request_id = current_setting('t.r1')::uuid and item_id = current_setting('t.tmt')::uuid;
select set_config('t.l_sand', id::text, true) from public.material_request_lines where request_id = current_setting('t.r1')::uuid and item_id = current_setting('t.sand')::uuid;
select public.submit_request(current_setting('t.r1')::uuid);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.approve_request(current_setting('t.r1')::uuid);

-- Buy: cement from A, TMT from B, sand with no vendor (a cash buy).
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select public.assign_purchase(current_setting('t.r1')::uuid, tests.get_user_id('rider@x.in'),
  jsonb_build_object(current_setting('t.l_cem'), current_setting('t.va'), current_setting('t.l_tmt'), current_setting('t.vb')));
select is((select array_agg(number order by number) from public.purchase_orders where request_id = current_setting('t.r1')::uuid),
  array[1, 2], 'one PO per vendor, numbered 1 and 2');
select is((select count(*)::int from public.purchase_order_lines l join public.purchase_orders o on o.id = l.po_id
           where o.request_id = current_setting('t.r1')::uuid), 2, 'the line with no vendor has no PO');
select is((select rate_paise from public.purchase_order_lines where request_line_id = current_setting('t.l_cem')::uuid), 42000::bigint,
  'PO line copies the rate');

-- Deliver 30 of 50 cement, all TMT, all sand.
select tests.authenticate_as(tests.get_user_id('rider@x.in'));
select set_config('t.bal', public.record_delivery(current_setting('t.r1')::uuid, jsonb_build_object(
  current_setting('t.l_cem'), '{"delivered_qty":30}'::jsonb, current_setting('t.l_tmt'), '{"delivered_qty":200}'::jsonb,
  current_setting('t.l_sand'), '{"delivered_qty":2}'::jsonb))::text, true);
select tests.clear_authentication();
select is((select count(*)::int from public.goods_receipts g join public.purchase_orders o on o.id = g.po_id
           where o.request_id = current_setting('t.r1')::uuid), 2, 'one GRN per PO');
select is((select l.variance_qty from public.goods_receipt_lines l join public.purchase_order_lines pl on pl.id = l.po_line_id
           where pl.request_line_id = current_setting('t.l_cem')::uuid), -20.000, 'cement variance −20');
select ok((select g.has_variance from public.goods_receipts g join public.purchase_orders o on o.id = g.po_id
           where o.vendor_id = current_setting('t.va')::uuid), 'cement GRN has a variance');
select ok(not (select g.has_variance from public.goods_receipts g join public.purchase_orders o on o.id = g.po_id
               where o.vendor_id = current_setting('t.vb')::uuid), 'TMT GRN has none');
select is((select array_agg(distinct status::text) from public.purchase_orders where request_id = current_setting('t.r1')::uuid),
  array['received'], 'both POs received');
select is((select count(*)::int from public.purchase_orders where request_id = current_setting('t.bal')::uuid), 0,
  'the balance draft has no PO yet');

-- Visibility
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.purchase_orders), 0, 'site engineer sees no POs');
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select is((select count(*)::int from public.list_purchase_orders(current_setting('t.f')::uuid, 'all')), 2, 'purchase manager lists both POs');
select is((select (j ->> 'total_paise')::bigint from public.list_purchase_orders(current_setting('t.f')::uuid, 'all') j
           where (j ->> 'number')::int = 1), 2100000::bigint, 'PO total is qty × rate');

-- Cancel the balance request after it is bought: its open PO is cancelled.
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.submit_request(current_setting('t.bal')::uuid);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.approve_request(current_setting('t.bal')::uuid);
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select public.assign_purchase(current_setting('t.bal')::uuid, tests.get_user_id('rider@x.in'),
  (select jsonb_object_agg(id::text, current_setting('t.va')) from public.material_request_lines where request_id = current_setting('t.bal')::uuid));
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.cancel_request(current_setting('t.bal')::uuid);
select is((select status::text from public.purchase_orders where request_id = current_setting('t.bal')::uuid), 'cancelled',
  'cancelling the request cancels its PO');

select * from finish();
rollback;
