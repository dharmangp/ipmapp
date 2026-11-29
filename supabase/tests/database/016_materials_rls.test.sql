-- Materials, stock and FF&E visibility: locations are project sites (project visibility) or firm stores
-- (core roles). Requests are also visible to their requester and rider. Request files follow the request.
begin;
select plan(20);

select tests.create_user('adm@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se1@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('lab@x.in');
select tests.create_user('b@g.in');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select set_config('t.g', public.create_firm('Firm G', null)::text, true);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se1@x.in','se2@x.in']) e;
select public.invite_member(current_setting('t.f')::uuid, 'lab@x.in', null, '{labour}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se1@x.in')]);

-- Rows inserted directly (RPCs come in later tasks).
select tests.clear_authentication();
insert into public.stores (id, firm_id, name) values ('00000000-0000-0000-0000-00000000005a', current_setting('t.f')::uuid, 'Main Store');
insert into public.catalog_items (id, firm_id, name, unit) values ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, 'Cement OPC 53', 'bag');
insert into public.material_requests (id, firm_id, number, project_id, kind, requested_by)
  values ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 1, current_setting('t.p')::uuid, 'standard', tests.get_user_id('se1@x.in'));
insert into public.material_requests (id, firm_id, number, store_id, kind, requested_by)
  values ('00000000-0000-0000-0000-0000000000a2', current_setting('t.f')::uuid, 2, '00000000-0000-0000-0000-00000000005a', 'standard', tests.get_user_id('pu@x.in'));
insert into public.material_requests (id, firm_id, number, project_id, kind, requested_by)
  values ('00000000-0000-0000-0000-0000000000a3', current_setting('t.f')::uuid, 3, current_setting('t.p')::uuid, 'photo', tests.get_user_id('lab@x.in'));
insert into public.material_request_lines (firm_id, request_id, position, item_id, qty, rate_paise)
  values (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000a1', 1, '00000000-0000-0000-0000-0000000000c1', 50, 42000);
insert into public.stock_movements (firm_id, item_id, project_id, qty, kind)
  values (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000c1', current_setting('t.p')::uuid, 50, 'delivery');
insert into public.stock_movements (firm_id, item_id, store_id, qty, kind)
  values (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000005a', 20, 'delivery');
insert into public.ffe_items (firm_id, project_id, room, name, category)
  values (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Living', 'Sofa 3-seater', 'furniture');
insert into storage.objects (bucket_id, name)
  values ('project-files', current_setting('t.f') || '/materials/00000000-0000-0000-0000-0000000000a1/x.jpg');
select throws_ok(
  format($$ insert into public.stock_movements (firm_id, item_id, project_id, store_id, qty, kind)
            values (%L, '00000000-0000-0000-0000-0000000000c1', %L, '00000000-0000-0000-0000-00000000005a', 1, 'delivery') $$,
         current_setting('t.f'), current_setting('t.p')),
  '23514', null, 'a location is a project or a store, never both');

-- Admin and purchase manager see everything in the firm.
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is((select count(*)::int from public.material_requests), 3, 'admin sees all requests');
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select is((select count(*)::int from public.material_requests), 3, 'purchase manager sees all requests');
select is((select count(*)::int from public.stock_movements), 2, 'purchase manager sees site and store stock');

-- Site engineer on the project.
select tests.authenticate_as(tests.get_user_id('se1@x.in'));
select is((select count(*)::int from public.material_requests where project_id is not null), 2, 'SE1 sees P1 requests');
select is((select count(*)::int from public.material_requests where store_id is not null), 1, 'SE1 sees the store request (core role)');
select is((select count(*)::int from public.stock_movements where project_id is not null), 1, 'SE1 sees P1 stock');
select is((select count(*)::int from public.list_ffe(current_setting('t.p')::uuid)), 1, 'SE1 sees the P1 FF&E item');
select is((select count(*)::int from storage.objects where name like current_setting('t.f') || '/materials/%'), 1, 'SE1 reads the request photo');

-- Review Focus #5.
select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select is((select count(*)::int from public.material_requests where project_id is not null), 0, 'SE2 (not on P1) sees no P1 requests');
select is((select count(*)::int from public.material_request_lines), 0, 'SE2 sees no P1 request lines');
select is((select count(*)::int from public.stock_movements where project_id is not null), 0, 'SE2 sees no P1 stock');
select throws_ok(format($q$ select public.list_ffe(%L) $q$, current_setting('t.p')), 'P0001', 'not_authorized', 'SE2 sees no P1 FF&E');
select is((select count(*)::int from storage.objects where name like current_setting('t.f') || '/materials/%'), 0, 'SE2 cannot read the P1 request photo');

select tests.authenticate_as(tests.get_user_id('lab@x.in'));
select is((select count(*)::int from public.stock_movements where store_id is not null), 0, 'labour sees no store stock');
select is((select count(*)::int from public.material_requests where store_id is not null), 0, 'labour sees no store request');
select is((select array_agg(number) from public.material_requests), array[3], 'labour sees only their own photo request');

select tests.authenticate_as(tests.get_user_id('b@g.in'));
select is((select count(*)::int from public.material_requests) + (select count(*)::int from public.stock_movements)
          + (select count(*)::int from public.catalog_items) + (select count(*)::int from public.stores)
          + (select count(*)::int from public.ffe_items), 0, 'another firm sees nothing');
select is((select count(*)::int from storage.objects where name like current_setting('t.f') || '/%'), 0, 'another firm reads no files');

select ok(not has_function_privilege('authenticated', 'public.location_firm(uuid, uuid)', 'execute'),
  'location_firm is internal');

select * from finish();
rollback;
