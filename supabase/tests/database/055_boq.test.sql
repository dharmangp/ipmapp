-- BOQ import (targets, maths, invalid rows), Measurement Book with progress sync, change orders, and the summary
-- (money hidden without money rights).
begin;
select plan(21);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('dev@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'dev@x.in', null, '{designer}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('pm@x.in'), tests.get_user_id('dev@x.in'), tests.get_user_id('se@x.in')]);
select tests.clear_authentication();
select set_config('t.a16', (select id::text from public.activities where project_id = current_setting('t.p')::uuid and code = '16'), true);

select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select is(public.import_boq(current_setting('t.p')::uuid, '{"target":{"kind":"new_phase"},"lines":[
  {"code":"K1","item":"Kitchen shutters","category":"Kitchen","unit":"sqm","qty":12,"rate_paise":420000},
  {"code":"W1","item":"Wardrobe","category":"Bedroom","unit":"nos","qty":2,"amount_paise":9000000},
  {"item":"Zero row","unit":"nos","qty":0,"rate_paise":100},
  {"item":"Mismatch","unit":"nos","qty":2,"rate_paise":10000,"amount_paise":50000}]}')
  - 'mismatched' || jsonb_build_object('mismatched', jsonb_array_length(public.import_boq(current_setting('t.p')::uuid, '{"target":{"kind":"new_phase"},"lines":[]}') -> 'mismatched')),
  '{"inserted": 3, "invalid": [2], "mismatched": 0}'::jsonb, 'first import: 3 added, row 2 invalid (empty second import is harmless)');
select tests.clear_authentication();
select is((select rate_paise from public.boq_lines where item = 'Wardrobe'), 4500000::bigint, 'amount-only row gets rate = amount / qty');
select is((select count(*)::int from public.project_phases where project_id = current_setting('t.p')::uuid and name = 'BOQ items'), 1, 'a BOQ items phase');
select is((select count(*)::int from public.activities a join public.project_phases ph on ph.id = a.phase_id
           where ph.project_id = current_setting('t.p')::uuid and ph.name = 'BOQ items'), 3, 'one activity per valid line');
select ok((select bool_and(l.activity_id is not null) from public.boq_lines l), 'every line is linked to its activity');
select is((select name from public.activities a join public.boq_lines l on l.activity_id = a.id where l.code = 'K1'), 'K1 Kitchen shutters',
  'activity named code + item');

select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select is(public.import_boq(current_setting('t.p')::uuid, '{"target":{"kind":"new_phase"},"lines":[
  {"item":"Mismatch two","unit":"nos","qty":2,"rate_paise":10000,"amount_paise":50000}]}') -> 'mismatched' -> 0 ->> 'row', '0',
  'a rate and amount mismatch is reported');
select public.import_boq(current_setting('t.p')::uuid, jsonb_build_object('target', jsonb_build_object('kind', 'activity', 'id', current_setting('t.a16')),
  'lines', '[{"item":"Laminate on shutters","unit":"sqm","qty":30,"rate_paise":15000}]'::jsonb));
select tests.clear_authentication();
select is((select count(*)::int from public.project_phases where project_id = current_setting('t.p')::uuid and name = 'BOQ items'), 1,
  'a second import reuses the phase');
select is((select a.parent_id::text from public.activities a join public.boq_lines l on l.activity_id = a.id where l.item = 'Laminate on shutters'),
  current_setting('t.a16'), 'under an activity: a sub-task');
select is((select count(*) from public.activities where project_id = current_setting('t.p')::uuid)::int,
          (select count(distinct code) from public.activities where project_id = current_setting('t.p')::uuid)::int, 'activity codes stay unique');
select set_config('t.k1', (select id::text from public.boq_lines where code = 'K1'), true);

-- Measurement Book
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.record_mb_entry(current_setting('t.k1')::uuid, current_date, 6, 'Ground floor');
select tests.clear_authentication();
select is((select progress_pct || ' ' || status from public.activities a join public.boq_lines l on l.activity_id = a.id where l.code = 'K1'),
  '50 in_progress', 'half measured: 50 % in progress');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.mb2', public.record_mb_entry(current_setting('t.k1')::uuid, current_date, 6, null)::text, true);
select tests.clear_authentication();
select is((select progress_pct || ' ' || status from public.activities a join public.boq_lines l on l.activity_id = a.id where l.code = 'K1'),
  '100 done', 'fully measured: done');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.record_mb_entry(%L, current_date, 0, null) $$, current_setting('t.k1')), 'P0001', 'invalid_input', 'qty must be positive');
select throws_ok(format($$ select public.record_mb_entry(%L, current_date + 3, 1, null) $$, current_setting('t.k1')), 'P0001', 'invalid_dates', 'no future dates');
select throws_ok(format($$ select public.import_boq(%L, '{"target":{"kind":"new_phase"},"lines":[]}') $$, current_setting('t.p')),
  'P0001', 'not_authorized', 'site engineer cannot import');

-- Change order: draft does not count; approved does
select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select set_config('t.v', public.record_change_order(current_setting('t.k1')::uuid, '{"qty_change":3,"description":"Two extra shutters"}')::text, true);
select tests.clear_authentication();
select is((select amount_paise || ' ' || status from public.variations where id = current_setting('t.v')::uuid), '1260000 draft', 'default amount = qty x rate');
select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select is((select (l ->> 'contract_qty')::numeric from jsonb_array_elements(public.boq_summary(current_setting('t.p')::uuid) -> 'lines') l
           where l ->> 'code' = 'K1'), 12::numeric, 'a draft change order does not count');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.set_variation_status(current_setting('t.v')::uuid, 'approved');
select tests.clear_authentication();
select is((select progress_pct || ' ' || status from public.activities a join public.boq_lines l on l.activity_id = a.id where l.code = 'K1'),
  '80 in_progress', 'approved change: 12 of 15 measured');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is((select (l ->> 'contract_paise') || ' ' || (l ->> 'done_paise') || ' ' || ((l ->> 'measured_qty')::numeric)::int
           from jsonb_array_elements(public.boq_summary(current_setting('t.p')::uuid) -> 'lines') l where l ->> 'code' = 'K1'),
  '6300000 5040000 12', 'contract and done for the line');
select is((public.boq_summary(current_setting('t.p')::uuid) -> 'totals' ->> 'contract_paise')::bigint,
  (select sum((l ->> 'contract_paise')::bigint)::bigint from jsonb_array_elements(public.boq_summary(current_setting('t.p')::uuid) -> 'lines') l), 'totals add up');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select ok((select bool_and(l ->> 'rate_paise' is null and l ->> 'contract_paise' is null and l ->> 'done_paise' is null)
           from jsonb_array_elements(public.boq_summary(current_setting('t.p')::uuid) -> 'lines') l)
      and public.boq_summary(current_setting('t.p')::uuid) -> 'totals' ->> 'contract_paise' is null, 'no money for the site engineer');

select * from finish();
rollback;
