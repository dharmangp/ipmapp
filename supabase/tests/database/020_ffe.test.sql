-- FF&E schedule: lines, manual status moves, one-step ordering of approved bought lines, delivery updates,
-- import and the budget/actual summary.
begin;
select plan(20);

select tests.create_user('adm@x.in');
select tests.create_user('des@x.in');
select tests.create_user('se@x.in');
select tests.create_user('rider@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'des@x.in', null, '{designer}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'rider@x.in', null, '{rider}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('des@x.in'), tests.get_user_id('se@x.in')]);
select set_config('t.a14', id::text, true) from public.activities where project_id = current_setting('t.p')::uuid and code = '14';

-- Lines
select tests.authenticate_as(tests.get_user_id('des@x.in'));
select set_config('t.sofa', public.upsert_ffe_item(current_setting('t.p')::uuid, jsonb_build_object(
  'room', 'Living', 'name', 'Sofa 3-seater', 'category', 'furniture', 'supply_mode', 'bought', 'brand', 'Urban Ladder',
  'budget_rate_paise', 4500000, 'activity_ids', jsonb_build_array(current_setting('t.a14'))))::text, true);
select is((select count(*)::int from public.ffe_item_activities where ffe_item_id = current_setting('t.sofa')::uuid), 1, 'linked to an activity');
select set_config('t.ward', public.upsert_ffe_item(current_setting('t.p')::uuid,
  '{"room":"Master Bedroom","name":"Wardrobe shutters","category":"furniture","supply_mode":"in_house","qty":2}')::text, true);
select throws_ok(format($$ select public.upsert_ffe_item(%L, '{"room":"Living","name":"Lamp","activity_ids":["00000000-0000-0000-0000-000000000001"]}') $$,
  current_setting('t.p')), 'P0001', 'invalid_input', 'activity must belong to the project');
select throws_ok(format($$ select public.upsert_ffe_item(%L, '{"room":"","name":"Lamp"}') $$, current_setting('t.p')),
  'P0001', 'invalid_input', 'room required');

-- Ordering rules
select throws_ok(format($$ select public.order_ffe_items(array[%L]::uuid[]) $$, current_setting('t.sofa')),
  'P0001', 'invalid_state', 'a specified line cannot be ordered');
select throws_ok(format($$ select public.set_ffe_status(%L, 'ordered') $$, current_setting('t.sofa')),
  'P0001', 'invalid_input', 'ordered is set by ordering only');
select public.set_ffe_status(current_setting('t.sofa')::uuid, 'awaiting_approval');
select public.set_ffe_status(current_setting('t.sofa')::uuid, 'approved');
select set_config('t.r', public.order_ffe_items(array[current_setting('t.sofa')::uuid])::text, true);
select is((select status::text || ':' || project_id::text from public.material_requests where id = current_setting('t.r')::uuid),
  'draft:' || current_setting('t.p'), 'draft request at the project');
select is((select count(*)::int || ':' || max(rate_paise) || ':' || max(ffe_item_id::text) from public.material_request_lines
           where request_id = current_setting('t.r')::uuid), '1:4500000:' || current_setting('t.sofa'), 'one line at budget rate, linked');
select is((select status::text from public.ffe_items where id = current_setting('t.sofa')::uuid), 'ordered', 'sofa is ordered');
select is((select count(*)::int from public.catalog_items where name = 'Sofa 3-seater' and brand = 'Urban Ladder'), 1, 'catalogue item created');
select public.set_ffe_status(current_setting('t.ward')::uuid, 'approved');
select throws_ok(format($$ select public.order_ffe_items(array[%L]::uuid[]) $$, current_setting('t.ward')),
  'P0001', 'invalid_state', 'in-house lines are not ordered');

-- Delivery marks it delivered
select public.submit_request(current_setting('t.r')::uuid);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.approve_request(current_setting('t.r')::uuid);
select public.assign_purchase(current_setting('t.r')::uuid, tests.get_user_id('rider@x.in'));
select public.record_delivery(current_setting('t.r')::uuid, (select jsonb_object_agg(id::text, '{"delivered_qty":1}'::jsonb)
  from public.material_request_lines where request_id = current_setting('t.r')::uuid));
select is((select status::text from public.ffe_items where id = current_setting('t.sofa')::uuid), 'delivered', 'delivery marks it delivered');
select tests.authenticate_as(tests.get_user_id('des@x.in'));
select lives_ok(format($$ select public.set_ffe_status(%L, 'installed') $$, current_setting('t.sofa')), 'installed after delivery');
select throws_ok(format($$ select public.delete_ffe_item(%L) $$, current_setting('t.sofa')), 'P0001', 'invalid_state', 'ordered lines cannot be deleted');
select lives_ok(format($$ select public.delete_ffe_item(%L) $$, current_setting('t.ward')), 'an unordered line can be deleted');

-- Summary
select is((select items || ':' || budget_paise || ':' || actual_paise from public.ffe_summary(current_setting('t.p')::uuid) where room = 'Living'),
  '1:4500000:4500000', 'Living: 1 item, budget ₹45,000, actual from the delivered rate');

-- Import
select is(public.import_ffe_items(current_setting('t.p')::uuid,
  '[{"room":"Kitchen","name":"Chimney","category":"appliance","qty":"1"},{"room":"Living","name":"Rug","category":"decor"}]'), 2, 'imported 2 rows');
select is((select string_agg(category::text || ':' || status::text, ',' order by name) from public.ffe_items
           where name in ('Chimney', 'Rug')), 'appliance:specified,furniture:specified', 'unknown category falls back to furniture');
select is((select count(*)::int from public.list_ffe(current_setting('t.p')::uuid)), 3, 'list_ffe returns the lines');

-- Rights
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.upsert_ffe_item(%L, '{"room":"Living","name":"Lamp"}') $$, current_setting('t.p')),
  'P0001', 'not_authorized', 'site engineer cannot edit the schedule');
select is((select count(*)::int from public.list_ffe(current_setting('t.p')::uuid)), 3, 'site engineer can read it');

select * from finish();
rollback;
