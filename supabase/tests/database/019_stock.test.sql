-- Computed stock: levels, thresholds, adjustments with reasons, transfers that never go negative,
-- per-item timeline, watchlist, low stock, most ordered.
begin;
select plan(26);

select tests.create_user('adm@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);
select set_config('t.s', public.upsert_store(current_setting('t.f')::uuid, '{"name":"Main Store"}')::text, true);
select set_config('t.site', jsonb_build_object('project_id', current_setting('t.p'))::text, true);
select set_config('t.store', jsonb_build_object('store_id', current_setting('t.s'))::text, true);
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.cem', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"Cement OPC 53","unit":"bag"}')::text, true);
select set_config('t.tmt', public.upsert_catalog_item(current_setting('t.f')::uuid, '{"name":"TMT 12mm","unit":"kg"}')::text, true);

select tests.clear_authentication();
insert into public.stock_movements (firm_id, item_id, project_id, qty, kind)
values (current_setting('t.f')::uuid, current_setting('t.cem')::uuid, current_setting('t.p')::uuid, 25, 'delivery');

-- Levels, thresholds, adjustments
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select is((select qty from public.stock_levels(current_setting('t.site')::jsonb) where item_id = current_setting('t.cem')::uuid),
  25::numeric, 'site holds 25 bags');
select public.set_stock_threshold(current_setting('t.site')::jsonb, current_setting('t.cem')::uuid, 30);
select is((select low from public.stock_levels(current_setting('t.site')::jsonb) where item_id = current_setting('t.cem')::uuid),
  true, 'below the minimum of 30 is low');
select public.adjust_stock(current_setting('t.site')::jsonb, current_setting('t.cem')::uuid, 'adjustment', 10, 'Recount');
select is((select qty::text || ':' || low from public.stock_levels(current_setting('t.site')::jsonb) where item_id = current_setting('t.cem')::uuid),
  '35.000:false', 'recount +10 gives 35, no longer low');
select throws_ok(format($$ select public.adjust_stock(%L, %L, 'adjustment', 1, '  ') $$, current_setting('t.site'), current_setting('t.cem')),
  'P0001', 'invalid_input', 'an adjustment needs a reason');
select throws_ok(format($$ select public.adjust_stock(%L, %L, 'delivery', 1, 'x') $$, current_setting('t.site'), current_setting('t.cem')),
  'P0001', 'invalid_input', 'deliveries come only from requests');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.adjust_stock(%L, %L, 'adjustment', 1, 'x') $$, current_setting('t.site'), current_setting('t.cem')),
  'P0001', 'not_authorized', 'site engineer cannot adjust stock');
select is((select count(*)::int from public.stock_levels(current_setting('t.site')::jsonb)), 1, 'site engineer on the project sees site stock');

-- Review Focus #2: transfers never take more than there is
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.t40', public.create_transfer(current_setting('t.f')::uuid, current_setting('t.site')::jsonb, current_setting('t.store')::jsonb,
  jsonb_build_array(jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 40)), null)::text, true);
select throws_ok(format($$ select public.pickup_transfer(%L) $$, current_setting('t.t40')), 'P0001', 'insufficient_stock', 'cannot pick up 40 of 35');
select is((select qty from public.stock_levels(current_setting('t.site')::jsonb) where item_id = current_setting('t.cem')::uuid), 35::numeric, 'site still 35');
select throws_ok(format($$ select public.create_transfer(%L, %L, %L, '[{"item_id":"%s","qty":1}]', null) $$,
  current_setting('t.f'), current_setting('t.site'), current_setting('t.site'), current_setting('t.cem')),
  'P0001', 'invalid_input', 'from and to must differ');
select public.cancel_transfer(current_setting('t.t40')::uuid);
select set_config('t.t20', public.create_transfer(current_setting('t.f')::uuid, current_setting('t.site')::jsonb, current_setting('t.store')::jsonb,
  jsonb_build_array(jsonb_build_object('item_id', current_setting('t.cem'), 'qty', 20)), 'For the next site')::text, true);
select public.pickup_transfer(current_setting('t.t20')::uuid);
select is((select qty from public.stock_levels(current_setting('t.site')::jsonb) where item_id = current_setting('t.cem')::uuid), 15::numeric, 'site 15 after pickup');
select is((select count(*)::int from public.stock_levels(current_setting('t.store')::jsonb)), 0, 'store has nothing while in transit');
select throws_ok(format($$ select public.cancel_transfer(%L) $$, current_setting('t.t20')), 'P0001', 'invalid_state', 'a picked-up transfer cannot be cancelled');
select public.receive_transfer(current_setting('t.t20')::uuid);
select is((select qty from public.stock_levels(current_setting('t.store')::jsonb) where item_id = current_setting('t.cem')::uuid), 20::numeric, 'store 20 after receipt');
select throws_ok(format($$ select public.receive_transfer(%L) $$, current_setting('t.t20')), 'P0001', 'invalid_state', 'cannot receive twice');
select throws_ok(format($$ select public.adjust_stock(%L, %L, 'disposal', 50, 'Scrap dealer') $$, current_setting('t.site'), current_setting('t.cem')),
  'P0001', 'insufficient_stock', 'cannot dispose of more than there is');
select throws_ok(format($$ select public.adjust_stock(%L, %L, 'adjustment', -16, 'Recount') $$, current_setting('t.site'), current_setting('t.cem')),
  'P0001', 'insufficient_stock', 'a negative recount cannot go below zero');
select is((select string_agg(number::text || ':' || status::text || ':' || to_name, ',' order by number)
           from public.list_transfers(current_setting('t.f')::uuid)), '1:cancelled:Main Store,2:received:Main Store', 'transfers listed with numbers');

-- Timeline
select is((select array_agg(kind::text order by ord) from (select kind, row_number() over () ord
           from public.item_timeline(current_setting('t.cem')::uuid, current_setting('t.site')::jsonb)) x),
  array['transfer_out', 'adjustment', 'delivery'], 'timeline newest first');
select is((select array_agg(balance order by ord) from (select balance, row_number() over () ord
           from public.item_timeline(current_setting('t.cem')::uuid, current_setting('t.site')::jsonb)) x),
  array[15, 35, 25]::numeric[], 'running balances 15, 35, 25');
select is((select ref from public.item_timeline(current_setting('t.cem')::uuid, current_setting('t.site')::jsonb) limit 1), 'TR-0002', 'transfer reference');

-- Watchlist and low stock
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.set_stock_watch(current_setting('t.cem')::uuid, true);
select is((select string_agg(location_name || ':' || qty::numeric::text || ':' || low, '|' order by location_name)
           from public.my_stock_watch(current_setting('t.f')::uuid)), 'Main Store:20.000:false|Sharma Residence:15.000:true',
  'watchlist shows each location');
select is((select string_agg(name || '@' || location_name, ',') from public.low_stock(current_setting('t.f')::uuid)),
  'Cement OPC 53@Sharma Residence', 'low stock lists cement at the site');
select public.set_stock_watch(current_setting('t.cem')::uuid, false);
select is((select count(*)::int from public.my_stock_watch(current_setting('t.f')::uuid)), 0, 'unwatched');
select public.set_stock_threshold(current_setting('t.site')::jsonb, current_setting('t.cem')::uuid, null);
select is((select count(*)::int from public.low_stock(current_setting('t.f')::uuid)), 0, 'threshold removed');

-- Most ordered
select tests.clear_authentication();
insert into public.material_requests (id, firm_id, number, project_id)
select ('00000000-0000-0000-0000-00000000000' || n)::uuid, current_setting('t.f')::uuid, n, current_setting('t.p')::uuid
from generate_series(1, 4) n;
insert into public.material_request_lines (firm_id, request_id, position, item_id, qty)
select current_setting('t.f')::uuid, ('00000000-0000-0000-0000-00000000000' || n)::uuid, 1,
       case when n < 4 then current_setting('t.cem')::uuid else current_setting('t.tmt')::uuid end, 1
from generate_series(1, 4) n;
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select array_agg(name || ':' || order_count) from public.most_ordered_items(current_setting('t.f')::uuid)),
  array['Cement OPC 53:3', 'TMT 12mm:1'], 'most ordered first');

select * from finish();
rollback;
