-- Material request lifecycle: draft → approval (rate marks) → buy → pickup → delivery (part delivery makes one
-- balance draft) → bill → verify (final). Recent orders, photo requests, lists, request files.
begin;
select plan(42);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se@x.in');
select tests.create_user('rider@x.in');
select tests.create_user('lab@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'rider@x.in', null, '{rider}');
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in'), tests.get_user_id('lab@x.in')]);
select set_config('t.loc', jsonb_build_object('project_id', current_setting('t.p'))::text, true);

select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.cem', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Cement OPC 53","unit":"bag"}')::text, true);
select set_config('t.tmt', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"TMT 12mm","unit":"kg"}')::text, true);
select set_config('t.ven', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Shree Traders"}')::text, true);

-- Draft and submit
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.r1', public.create_material_request(current_setting('t.f')::uuid, current_setting('t.loc')::jsonb,
  'standard', 'normal', jsonb_build_array(
    jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 50, 'rate_paise', 42000),
    jsonb_build_object('item_id', current_setting('t.tmt'), 'qty', 200, 'rate_paise', 6800)), 'For the slab')::text, true);
select set_config('t.l_cem', id::text, true) from public.material_request_lines where request_id = current_setting('t.r1')::uuid and item_id = current_setting('t.cem')::uuid;
select set_config('t.l_tmt', id::text, true) from public.material_request_lines where request_id = current_setting('t.r1')::uuid and item_id = current_setting('t.tmt')::uuid;
select is((select number from public.material_requests where id = current_setting('t.r1')::uuid), 1, 'first request is number 1');
select is((select status::text from public.material_requests where id = current_setting('t.r1')::uuid), 'draft', 'starts as draft');
select is((public.get_material_request(current_setting('t.r1')::uuid) -> 'can' ->> 'submit')::boolean, true, 'requester can submit');
select is((public.get_material_request(current_setting('t.r1')::uuid) -> 'can' ->> 'approve')::boolean, false, 'requester cannot approve');
select is(jsonb_array_length(public.get_material_request(current_setting('t.r1')::uuid) -> 'lines'), 2, 'detail has 2 lines');
select throws_ok(format($$ select public.create_material_request(%L, %L, 'standard', 'normal', '[{"item_id":"%s","qty":0,"rate_paise":1}]', null) $$,
  current_setting('t.f'), current_setting('t.loc'), current_setting('t.cem')), 'P0001', 'invalid_input', 'zero quantity refused');
select public.submit_request(current_setting('t.r1')::uuid);
select is((select status::text from public.material_requests where id = current_setting('t.r1')::uuid), 'pending_approval', 'submitted');
select throws_ok(format($$ select public.submit_request(%L) $$, current_setting('t.r1')), 'P0001', 'invalid_state', 'second submit refused');
select throws_ok(format($$ select public.approve_request(%L) $$, current_setting('t.r1')), 'P0001', 'not_authorized', 'site engineer cannot approve');

-- Reject needs a reason
select set_config('t.rx', public.create_material_request(current_setting('t.f')::uuid, current_setting('t.loc')::jsonb,
  'standard', 'normal', jsonb_build_array(jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 5, 'rate_paise', 40000)), null)::text, true);
select public.submit_request(current_setting('t.rx')::uuid);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.reject_request(%L, '  ') $$, current_setting('t.rx')), 'P0001', 'invalid_input', 'reject needs a reason');
select public.reject_request(current_setting('t.rx')::uuid, 'Already on site');
select is((select status::text || ':' || rejection_reason from public.material_requests where id = current_setting('t.rx')::uuid),
  'rejected:Already on site', 'rejected with reason');

-- Approve with a rate mark
select public.approve_request(current_setting('t.r1')::uuid, jsonb_build_object(current_setting('t.l_tmt'), 'wrong'));
select is((select status::text from public.material_requests where id = current_setting('t.r1')::uuid), 'approved', 'approved');
select is((select rate_status::text from public.material_request_lines where id = current_setting('t.l_tmt')::uuid), 'wrong', 'TMT rate marked wrong');
select is((select rate_status::text from public.material_request_lines where id = current_setting('t.l_cem')::uuid), 'approved', 'unmarked line approved');

-- Buy, pickup
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select throws_ok(format($$ select public.assign_purchase(%L, %L) $$, current_setting('t.r1'), tests.get_user_id('b@nowhere.in')),
  'P0001', 'invalid_input', 'rider must be a firm member');
select public.assign_purchase(current_setting('t.r1')::uuid, tests.get_user_id('rider@x.in'),
  jsonb_build_object(current_setting('t.l_cem'), current_setting('t.ven')));
select is((select status::text from public.material_requests where id = current_setting('t.r1')::uuid), 'waiting_delivery', 'waiting delivery');
select tests.authenticate_as(tests.get_user_id('rider@x.in'));
select is((select count(*)::int from public.material_requests), 1, 'rider sees the request assigned to them');
select public.mark_picked_up(current_setting('t.r1')::uuid);
select is((select status::text from public.material_requests where id = current_setting('t.r1')::uuid), 'picked_up', 'picked up');

-- Review Focus #1: part delivery, then a repeated delivery
select set_config('t.bal', coalesce(public.record_delivery(current_setting('t.r1')::uuid, jsonb_build_object(
  current_setting('t.l_cem'), jsonb_build_object('delivered_qty', 30, 'unavailable', false),
  current_setting('t.l_tmt'), jsonb_build_object('delivered_qty', 0, 'unavailable', true)))::text, ''), true);
select is((select status::text from public.material_requests where id = current_setting('t.r1')::uuid), 'delivered_bill_pending', 'delivered, bill pending');
select tests.clear_authentication();
select is((select coalesce(sum(qty), 0) from public.stock_movements where item_id = current_setting('t.cem')::uuid
           and project_id = current_setting('t.p')::uuid), 30::numeric, 'site stock of cement is 30');
select is((select coalesce(sum(qty), 0) from public.stock_movements where item_id = current_setting('t.tmt')::uuid), 0::numeric, 'no TMT stock');
select is((select count(*)::int from public.material_requests where parent_request_id = current_setting('t.r1')::uuid), 1, 'one balance draft');
select is((select id::text from public.material_requests where parent_request_id = current_setting('t.r1')::uuid), current_setting('t.bal'), 'its id is returned');
select is((select string_agg(i.name || ' ' || l.qty::numeric::text, ', ' order by l.position)
           from public.material_request_lines l join public.catalog_items i on i.id = l.item_id
           where l.request_id = current_setting('t.bal')::uuid), 'Cement OPC 53 20.000, TMT 12mm 200.000', 'balance holds 20 cement and 200 TMT');
select is((select status::text || ':' || requested_by::text from public.material_requests where id = current_setting('t.bal')::uuid),
  'draft:' || tests.get_user_id('se@x.in')::text, 'balance is a draft for the original requester');
select tests.authenticate_as(tests.get_user_id('rider@x.in'));
select throws_ok(format($$ select public.record_delivery(%L, %L) $$, current_setting('t.r1'), jsonb_build_object(
  current_setting('t.l_cem'), jsonb_build_object('delivered_qty', 30, 'unavailable', false),
  current_setting('t.l_tmt'), jsonb_build_object('delivered_qty', 0, 'unavailable', true))), 'P0001', 'invalid_state', 'second delivery refused');
select tests.clear_authentication();
select is((select sum(qty) from public.stock_movements where item_id = current_setting('t.cem')::uuid), 30::numeric, 'stock still 30');
select is((select count(*)::int from public.material_requests where parent_request_id = current_setting('t.r1')::uuid), 1, 'still one balance draft');

-- Bill and verify
select tests.authenticate_as(tests.get_user_id('rider@x.in'));
select public.record_bill(current_setting('t.r1')::uuid, 'gst', 'credit');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.verify_request(current_setting('t.r1')::uuid);
select is((select status::text || ':' || bill_type::text || ':' || payment_mode::text from public.material_requests
           where id = current_setting('t.r1')::uuid), 'verified:gst:credit', 'verified with GST bill on credit');

-- Review Focus #3: verified is final
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select throws_ok(format($$ select public.record_delivery(%L, '{}') $$, current_setting('t.r1')), 'P0001', 'invalid_state', 'no delivery after verify');
select throws_ok(format($$ select public.update_request_draft(%L, 'normal', '[]', null) $$, current_setting('t.r1')), 'P0001', 'invalid_state', 'purchase cannot edit after verify');
select throws_ok(format($$ select public.cancel_request(%L) $$, current_setting('t.r1')), 'P0001', 'invalid_state', 'no cancel after verify');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.update_request_draft(%L, 'normal', '[]', null) $$, current_setting('t.r1')), 'P0001', 'invalid_state', 'admin cannot edit after verify either');

-- Recent orders (14 days, same location; last rate needs rates.view)
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select is((select recent_count || ':' || last_rate_paise || ':' || last_vendor
           from public.recent_item_orders(current_setting('t.loc')::jsonb, array[current_setting('t.cem')::uuid])),
  '2:42000:Shree Traders', 'ordered twice here; last ₹420 from Shree Traders');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select last_rate_paise from public.recent_item_orders(current_setting('t.loc')::jsonb, array[current_setting('t.cem')::uuid])),
  null, 'rate hidden without rates.view');

-- Photo requests
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select throws_ok(format($$ select public.create_material_request(%L, %L, 'standard', 'normal', '[]', null) $$,
  current_setting('t.f'), current_setting('t.loc')), 'P0001', 'not_authorized', 'labour cannot raise a standard request');
select set_config('t.rp', public.create_material_request(current_setting('t.f')::uuid, current_setting('t.loc')::jsonb,
  'photo', 'jet', '[]', '10 bags of putty')::text, true);
select lives_ok(format($$ select public.submit_request(%L) $$, current_setting('t.rp')), 'labour submits a photo request without lines');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.approve_request(%L) $$, current_setting('t.rp')), 'P0001', 'invalid_input', 'cannot approve without lines');
select public.update_request_draft(current_setting('t.rp')::uuid, 'jet',
  jsonb_build_array(jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 10, 'rate_paise', 42000)), '10 bags of putty');
select lives_ok(format($$ select public.approve_request(%L) $$, current_setting('t.rp')), 'approved once lines are added');

-- Lists
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.submit_request(current_setting('t.bal')::uuid);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select is((select array_agg(id::text) from public.list_material_requests(current_setting('t.f')::uuid, 'to_approve')),
  array[current_setting('t.bal')], 'to_approve lists only pending requests');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.list_material_requests(current_setting('t.f')::uuid, 'to_approve')), 0, 'site engineer has nothing to approve');

-- Request files
select throws_ok(format($$ select public.register_request_file(%L, %L, 'x.jpg', 'image/jpeg', 10, 'photo') $$,
  current_setting('t.r1'), current_setting('t.f') || '/materials/' || current_setting('t.rp') || '/x.jpg'),
  'P0001', 'invalid_input', 'path must be under this request');

select * from finish();
rollback;
