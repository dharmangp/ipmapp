-- Stage 3 review fixes: rates only for rates.view (or your own request), FF&E lines released when their
-- request is cancelled/rejected/edited, non-bought FF&E reaches Installed, units fixed once in use.
begin;
select plan(25);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('lab@x.in');
select tests.create_user('des@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se@x.in','se2@x.in']) e;
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select public.invite_member(current_setting('t.f')::uuid, 'des@x.in', null, '{designer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in'),
  tests.get_user_id('se2@x.in'), tests.get_user_id('lab@x.in'), tests.get_user_id('des@x.in')]);
select set_config('t.cem', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Cement OPC 53","unit":"bag","default_rate_paise":42000}')::text, true);
select set_config('t.loose', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Cement loose","unit":"kg"}')::text, true);
select set_config('t.spare', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Spare item","unit":"nos"}')::text, true);
select set_config('t.loc', jsonb_build_object('project_id', current_setting('t.p'))::text, true);

-- Important 1: rates
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.r1', public.create_material_request(current_setting('t.f')::uuid, current_setting('t.loc')::jsonb, 'standard', 'normal',
  jsonb_build_array(jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 50, 'rate_paise', 42000)), null)::text, true);
select is((public.get_material_request(current_setting('t.r1')::uuid) -> 'lines' -> 0 ->> 'rate_paise')::bigint, 42000::bigint, 'requester sees their own rate');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select is((public.get_material_request(current_setting('t.r1')::uuid) -> 'lines' -> 0 ->> 'rate_paise')::bigint, 42000::bigint, 'rates.view holder sees the rate');
select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select is(public.get_material_request(current_setting('t.r1')::uuid) -> 'lines' -> 0 ->> 'rate_paise', null, 'labour does not see the rate');
select is((public.get_material_request(current_setting('t.r1')::uuid) ->> 'can_view_rates')::boolean, false, 'flag says rates hidden');
select is((select total_paise from public.list_material_requests(current_setting('t.f')::uuid, 'all') where id = current_setting('t.r1')::uuid),
  null, 'list total hidden from labour');
select is((select count(*)::int from public.material_request_lines), 0, 'labour cannot read lines directly');
select is((select count(*)::int from public.catalog_items), 0, 'labour cannot read catalogue rates');
select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select is(public.get_material_request(current_setting('t.r1')::uuid) -> 'lines' -> 0 ->> 'rate_paise', null, 'another site engineer does not see the rate');
-- An editor who can't see rates keeps the existing rate.
select public.update_request_draft(current_setting('t.r1')::uuid, 'turbo',
  jsonb_build_array(jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 60, 'rate_paise', 0)), null);
select tests.clear_authentication();
select is((select qty::text || ':' || rate_paise from public.material_request_lines where request_id = current_setting('t.r1')::uuid),
  '60.000:42000', 'quantity changed, hidden rate kept');

-- FF&E rates
select tests.authenticate_as(tests.get_user_id('des@x.in'));
select set_config('t.sofa', public.upsert_ffe_item(current_setting('t.p')::uuid,
  '{"room":"Living","name":"Sofa","supply_mode":"bought","budget_rate_paise":4500000}')::text, true);
select is((select (x ->> 'budget_rate_paise')::bigint from public.list_ffe(current_setting('t.p')::uuid) x), 4500000::bigint, 'designer sees FF&E budget');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select x ->> 'budget_rate_paise' from public.list_ffe(current_setting('t.p')::uuid) x), null, 'site engineer does not see FF&E budget');
select is((select budget_paise from public.ffe_summary(current_setting('t.p')::uuid) limit 1), null, 'summary budget hidden');
select is((select count(*)::int from public.ffe_items), 0, 'FF&E rates not readable directly without the right');

-- Important 2: FF&E lines released when their request goes away
select tests.authenticate_as(tests.get_user_id('des@x.in'));
select public.set_ffe_status(current_setting('t.sofa')::uuid, 'approved');
select set_config('t.o1', public.order_ffe_items(array[current_setting('t.sofa')::uuid])::text, true);
select public.cancel_request(current_setting('t.o1')::uuid);
select is((select status::text from public.ffe_items where id = current_setting('t.sofa')::uuid), 'approved', 'cancelled order → back to approved');
select set_config('t.o2', public.order_ffe_items(array[current_setting('t.sofa')::uuid])::text, true);
select public.submit_request(current_setting('t.o2')::uuid);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.reject_request(current_setting('t.o2')::uuid, 'Wrong vendor');
select is((select status::text from public.ffe_items where id = current_setting('t.sofa')::uuid), 'approved', 'rejected order → back to approved');
select tests.authenticate_as(tests.get_user_id('des@x.in'));
select set_config('t.o3', public.order_ffe_items(array[current_setting('t.sofa')::uuid])::text, true);
select public.update_request_draft(current_setting('t.o3')::uuid, 'normal',
  jsonb_build_array(jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 1, 'rate_paise', 100)), null);
select is((select status::text from public.ffe_items where id = current_setting('t.sofa')::uuid), 'approved', 'line removed from the draft → back to approved');
select set_config('t.o4', public.order_ffe_items(array[current_setting('t.sofa')::uuid])::text, true);
select is((select status::text from public.ffe_items where id = current_setting('t.sofa')::uuid), 'ordered', 'can be ordered again');
select public.update_request_draft(current_setting('t.o4')::uuid, 'jet',
  (select jsonb_agg(jsonb_build_object('item_id', item_id, 'qty', qty, 'rate_paise', rate_paise, 'ffe_item_id', ffe_item_id))
   from public.material_request_lines where request_id = current_setting('t.o4')::uuid), null);
select is((select status::text from public.ffe_items where id = current_setting('t.sofa')::uuid), 'ordered', 'kept line keeps it ordered');

-- Important 3: client-supplied and in-house lines reach Installed by hand
select set_config('t.ch', public.upsert_ffe_item(current_setting('t.p')::uuid,
  '{"room":"Living","name":"Chandelier","supply_mode":"client_supplied"}')::text, true);
select public.set_ffe_status(current_setting('t.ch')::uuid, 'approved');
select lives_ok(format($$ select public.set_ffe_status(%L, 'delivered') $$, current_setting('t.ch')), 'client-supplied marked delivered');
select lives_ok(format($$ select public.set_ffe_status(%L, 'installed') $$, current_setting('t.ch')), 'then installed');
select set_config('t.lamp', public.upsert_ffe_item(current_setting('t.p')::uuid, '{"room":"Living","name":"Lamp","supply_mode":"bought"}')::text, true);
select public.set_ffe_status(current_setting('t.lamp')::uuid, 'approved');
select throws_ok(format($$ select public.set_ffe_status(%L, 'delivered') $$, current_setting('t.lamp')),
  'P0001', 'invalid_input', 'bought lines are delivered only by a delivery');

-- Important 4: units are fixed once in use
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select throws_ok(format($$ select public.merge_catalog_items(%L, array[%L]::uuid[]) $$, current_setting('t.cem'), current_setting('t.loose')),
  'P0001', 'invalid_input', 'cannot merge items with different units');
select throws_ok(format($$ select public.upsert_catalog_item(%L, jsonb_build_object('id', %L, 'name', 'Cement OPC 53', 'unit', 'kg')) $$,
  current_setting('t.f'), current_setting('t.cem')), 'P0001', 'invalid_input', 'unit of an item in use cannot change');
select lives_ok(format($$ select public.upsert_catalog_item(%L, jsonb_build_object('id', %L, 'name', 'Spare item', 'unit', 'box')) $$,
  current_setting('t.f'), current_setting('t.spare')), 'unit of an unused item can change');
select lives_ok(format($$ select public.upsert_catalog_item(%L, jsonb_build_object('id', %L, 'name', 'Cement OPC 53 Grade', 'unit', 'BAG')) $$,
  current_setting('t.f'), current_setting('t.cem')), 'renaming an item in use is fine');

select * from finish();
rollback;
