-- Running bills: drafts from measured BOQ lines, never billing more than measured (any non-cancelled invoice, later
-- edits included); cancelling frees quantity; MB deletions can't drop below billed.
begin;
select plan(12);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever', state_code = '27' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence',
  '{"start_date":"2026-11-01","client_name":"Mr Sharma"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in')]);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.import_boq(current_setting('t.p')::uuid, '{"target":{"kind":"new_phase"},"lines":[
  {"code":"K1","item":"Kitchen shutters","unit":"sqm","qty":15,"rate_paise":420000}]}');
select set_config('t.k1', (select id::text from public.boq_lines limit 1), true);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.record_mb_entry(current_setting('t.k1')::uuid, current_date, 6, null);
select set_config('t.mb2', public.record_mb_entry(current_setting('t.k1')::uuid, current_date, 6, null)::text, true);

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select set_config('t.i1', public.create_running_bill(current_setting('t.p')::uuid,
  jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('boq_line_id', current_setting('t.k1'), 'qty', 8))))::text, true);
select tests.clear_authentication();
select is((select l.qty::int || ' ' || l.rate_paise || ' ' || l.gst_rate::int || ' ' || l.description || ' ' || i.status || ' ' || i.client_name
           from public.sales_invoice_lines l join public.sales_invoices i on i.id = l.invoice_id
           where i.id = current_setting('t.i1')::uuid and l.boq_line_id = current_setting('t.k1')::uuid),
  '8 420000 18 K1 Kitchen shutters (BOQ) draft Mr Sharma', 'a draft running bill for 8 sqm');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select is((select (l ->> 'billed_qty')::numeric::int || ' ' || (l ->> 'billable_qty')::numeric::int
           from jsonb_array_elements(public.boq_summary(current_setting('t.p')::uuid) -> 'lines') l), '8 4', 'billed 8, billable 4');
select is((select count(*)::int from public.running_bill_lines(current_setting('t.p')::uuid)), 1, 'the line is still billable');
select throws_ok(format($$ select public.create_running_bill(%L, %L) $$, current_setting('t.p'),
  jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('boq_line_id', current_setting('t.k1'), 'qty', 5)))),
  'P0001', 'over_billed', 'more than measured is refused');
select set_config('t.i2', public.create_running_bill(current_setting('t.p')::uuid,
  jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('boq_line_id', current_setting('t.k1'), 'qty', 4))))::text, true);
select is((select count(*)::int from public.running_bill_lines(current_setting('t.p')::uuid)), 0, 'fully billed');

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select throws_ok(format($$ select public.save_invoice_draft(%L) $$, jsonb_build_object('id', current_setting('t.i1'), 'project_id', current_setting('t.p'),
  'lines', jsonb_build_array(jsonb_build_object('description', 'K1', 'qty', 9, 'rate_paise', 420000, 'boq_line_id', current_setting('t.k1'))))),
  'P0001', 'over_billed', 'editing a draft above measured is refused');
select lives_ok(format($$ select public.save_invoice_draft(%L) $$, jsonb_build_object('id', current_setting('t.i1'), 'project_id', current_setting('t.p'),
  'lines', jsonb_build_array(jsonb_build_object('description', 'K1', 'qty', 8, 'rate_paise', 420000, 'boq_line_id', current_setting('t.k1'))))),
  'an edit within measured is fine');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.delete_mb_entry(%L) $$, current_setting('t.mb2')), 'P0001', 'over_billed',
  'measured cannot fall below billed');

select tests.clear_authentication();
update public.sales_invoices set status = 'cancelled' where id = current_setting('t.i2')::uuid;
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select is((select (l ->> 'billable_qty')::numeric::int from jsonb_array_elements(public.boq_summary(current_setting('t.p')::uuid) -> 'lines') l), 4,
  'cancelling frees its quantity');
select lives_ok(format($$ select public.create_running_bill(%L, %L) $$, current_setting('t.p'),
  jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('boq_line_id', current_setting('t.k1'), 'qty', 4)))), 'and it can be billed again');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.create_running_bill(%L, '{"lines":[]}') $$, current_setting('t.p')), 'P0001', 'not_authorized',
  'site engineer cannot raise running bills');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.save_invoice_draft(%L) $$, jsonb_build_object('project_id', current_setting('t.p'),
  'lines', '[{"description":"x","qty":1,"rate_paise":1}]'::jsonb)), 'P0001', 'not_authorized', 'the PM still cannot draft free invoices');

select * from finish();
rollback;
