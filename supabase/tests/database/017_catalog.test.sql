-- Catalogue (duplicates, import, merge keeps stock), vendors, stores.
begin;
select plan(18);

select tests.create_user('adm@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);

-- Duplicate rules
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.cem', public.upsert_catalog_item(current_setting('t.f')::uuid,
  '{"name":"Cement OPC 53","brand":"UltraTech","size":"50kg","unit":"bag","default_rate_paise":42000}')::text, true);
select isnt(nullif(current_setting('t.cem'), ''), null, 'catalogue item added');
select throws_ok(format($$ select public.upsert_catalog_item(%L, '{"name":"cement opc 53","brand":"ultratech","size":"50KG","unit":"Bag"}') $$,
  current_setting('t.f')), 'P0001', 'invalid_input', 'same name, brand, size and unit is a duplicate');
select lives_ok(format($$ select public.upsert_catalog_item(%L, '{"name":"Cement OPC 53","brand":"ACC","size":"50kg","unit":"bag"}') $$,
  current_setting('t.f')), 'another brand is a different item');
select throws_ok(format($$ select public.upsert_catalog_item(%L, '{"name":"  ","unit":"bag"}') $$, current_setting('t.f')),
  'P0001', 'invalid_input', 'name required');
select throws_ok(format($$ select public.upsert_catalog_item(%L, '{"name":"Sand"}') $$, current_setting('t.f')),
  'P0001', 'invalid_input', 'unit required');
select lives_ok(format($$ select public.upsert_catalog_item(%L, jsonb_build_object('id', %L, 'name', 'Cement OPC 53 Grade',
  'brand', 'UltraTech', 'size', '50kg', 'unit', 'bag')) $$, current_setting('t.f'), current_setting('t.cem')), 'edit by id');
select is((select name from public.catalog_items where id = current_setting('t.cem')::uuid), 'Cement OPC 53 Grade', 'edit saved');

-- Import
select is(public.import_catalog_items(current_setting('t.f')::uuid,
  '[{"name":"TMT 12mm","unit":"kg"},{"name":"River sand","unit":"cft"},{"name":"Cement OPC 53 Grade","brand":"UltraTech","size":"50kg","unit":"bag"}]'),
  2, 'import inserts new rows and skips duplicates');

-- Rights
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.upsert_catalog_item(%L, '{"name":"Putty","unit":"kg"}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'site engineer cannot edit the catalogue');

-- Review Focus #4: merge keeps stock
select tests.clear_authentication();
insert into public.catalog_items (id, firm_id, name, unit) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'Gypsum board', 'nos'),
  ('00000000-0000-0000-0000-0000000000a2', current_setting('t.f')::uuid, 'Gypsum Board 12.5mm', 'nos');
insert into public.stock_movements (firm_id, item_id, project_id, qty, kind) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, 50, 'delivery'),
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a2', current_setting('t.p')::uuid, 30, 'delivery');
insert into public.stock_thresholds (firm_id, item_id, project_id, min_qty) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', current_setting('t.p')::uuid, 10),
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a2', current_setting('t.p')::uuid, 20);
insert into public.stock_watch (user_id, firm_id, item_id) values
  (tests.get_user_id('se@x.in'), current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a2');
insert into public.material_requests (id, firm_id, number, project_id) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, 1, current_setting('t.p')::uuid);
insert into public.material_request_lines (firm_id, request_id, position, item_id, qty) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000b1', 1, '00000000-0000-0000-0000-0000000000a2', 5);

select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select throws_ok($$ select public.merge_catalog_items('00000000-0000-0000-0000-0000000000a1',
  array['00000000-0000-0000-0000-0000000000a1']::uuid[]) $$, 'P0001', 'invalid_input', 'cannot merge an item into itself');
select public.merge_catalog_items('00000000-0000-0000-0000-0000000000a1', array['00000000-0000-0000-0000-0000000000a2']::uuid[]);
select is((select sum(qty) from public.stock_movements where item_id = '00000000-0000-0000-0000-0000000000a1'
           and project_id = current_setting('t.p')::uuid), 80::numeric, 'stock of the kept item is 80');
select is((select active::text || ':' || merged_into::text from public.catalog_items where id = '00000000-0000-0000-0000-0000000000a2'),
  'false:00000000-0000-0000-0000-0000000000a1', 'merged item is inactive and points at the kept one');
select is((select min_qty from public.stock_thresholds where item_id = '00000000-0000-0000-0000-0000000000a1'), 20::numeric,
  'threshold merged, larger minimum kept');
select tests.clear_authentication();
select is((select item_id::text from public.stock_watch where user_id = tests.get_user_id('se@x.in')),
  '00000000-0000-0000-0000-0000000000a1', 'watch entry moved to the kept item');
select is((select count(*)::int from public.material_request_lines where item_id = '00000000-0000-0000-0000-0000000000a2')
        + (select count(*)::int from public.stock_movements where item_id = '00000000-0000-0000-0000-0000000000a2')
        + (select count(*)::int from public.stock_thresholds where item_id = '00000000-0000-0000-0000-0000000000a2'),
  0, 'nothing references the merged item');

-- Vendors
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.v', public.upsert_vendor(current_setting('t.f')::uuid,
  '{"name":"Shree Traders","phone":"098765 43210","gstin":"27aapfu0939f1zv"}')::text, true);
select is((select gstin || ' ' || phone from public.vendors where id = current_setting('t.v')::uuid),
  '27AAPFU0939F1ZV +919876543210', 'GSTIN upper-cased, phone normalised');
select throws_ok(format($$ select public.upsert_vendor(%L, '{"name":"Bad GST","gstin":"27AAPFU0939F1ZX"}') $$, current_setting('t.f')),
  'P0001', 'invalid_gstin', 'bad GSTIN refused');

-- Stores: admin only
select throws_ok(format($$ select public.upsert_store(%L, '{"name":"Main Store"}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'only admins add stores');

select * from finish();
rollback;
