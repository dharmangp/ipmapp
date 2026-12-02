-- Stage 7B review fixes: running-bill drafts keep their BOQ links through edits (and get_invoice returns them);
-- the wages journal credits the worker; credit notes are Credit Note vouchers; colliding default ledger names differ.
begin;
select plan(7);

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
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01","client_name":"Mr Sharma"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in')]);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.import_boq(current_setting('t.p')::uuid, '{"target":{"kind":"new_phase"},"lines":[{"code":"K1","item":"Shutters","unit":"sqm","qty":12,"rate_paise":420000}]}');
select set_config('t.k1', (select id::text from public.boq_lines limit 1), true);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select public.record_mb_entry(current_setting('t.k1')::uuid, current_date, 12, null);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select set_config('t.i', public.create_running_bill(current_setting('t.p')::uuid,
  jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('boq_line_id', current_setting('t.k1'), 'qty', 8))))::text, true);

-- C1: the editor round-trip
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is((public.get_invoice(current_setting('t.i')::uuid) -> 'line_refs' -> 0 ->> 'boq_line_id'), current_setting('t.k1'), 'get_invoice returns the BOQ link');
select throws_ok(format($$ select public.save_invoice_draft(%L) $$, jsonb_build_object('id', current_setting('t.i'), 'project_id', current_setting('t.p'),
  'lines', '[{"description":"K1 Shutters (BOQ)","qty":10,"rate_paise":420000}]'::jsonb)), 'P0001', 'invalid_input',
  'a running-bill draft cannot lose its BOQ link');
select lives_ok(format($$ select public.save_invoice_draft(%L) $$, jsonb_build_object('id', current_setting('t.i'), 'project_id', current_setting('t.p'),
  'lines', jsonb_build_array(jsonb_build_object('description', 'K1 Shutters (BOQ)', 'qty', 9, 'rate_paise', 420000, 'boq_line_id', current_setting('t.k1'))))),
  'an edit keeping the link is fine');

-- I3, I4, I6: Tally
select tests.clear_authentication();
insert into public.workers (id, firm_id, name, pay_type, daily_wage_paise) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 'Ramesh', 'daily', 70000),
  ('00000000-0000-0000-0000-0000000000a2', current_setting('t.f')::uuid, 'Ramesh', 'daily', 60000);
insert into public.salary_sheets (id, firm_id, month, status) values ('00000000-0000-0000-0000-0000000000d1', current_setting('t.f')::uuid, '2026-11-01', 'paid');
insert into public.salary_sheet_lines (firm_id, sheet_id, worker_id, gross_paise, ot_paise, deductions_paise, advance_recovered_paise, net_paise) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000a1', 2100000, 100000, 50000, 200000, 1950000);
insert into public.sales_invoices (id, firm_id, kind, status, project_id, number, fy, issue_date, client_name, place_of_supply,
                                   taxable_paise, cgst_paise, sgst_paise, total_paise, original_invoice_id) values
  ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, 'tax_invoice', 'issued', current_setting('t.p')::uuid, 'INV/1', '2026-27', '2026-11-15',
   'Mr Sharma', '27', 100000, 9000, 9000, 118000, null),
  ('00000000-0000-0000-0000-0000000000c2', current_setting('t.f')::uuid, 'credit_note', 'issued', current_setting('t.p')::uuid, 'CN/1', '2026-27', '2026-11-20',
   'Mr Sharma', '27', 10000, 900, 900, 11800, '00000000-0000-0000-0000-0000000000c1');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is((select string_agg((e ->> 'kind') || '=' || (e ->> 'amount_paise'), ', ' order by (e ->> 'amount_paise')::bigint desc)
           from jsonb_array_elements(public.tally_vouchers(current_setting('t.f')::uuid, 'journal', '2026-11-01', '2026-11-30', false) -> 'vouchers') x,
                jsonb_array_elements(x -> 'entries') e),
  'wages=2200000, salary_deductions=-50000, worker=-2150000', 'the wages journal credits the worker with earned less deductions');
select is((select string_agg((x ->> 'number') || '=' || (x ->> 'vch_type'), ', ' order by x ->> 'number')
           from jsonb_array_elements(public.tally_vouchers(current_setting('t.f')::uuid, 'sales', '2026-11-01', '2026-11-30', false) -> 'vouchers') x),
  'CN/1=Credit Note, INV/1=Sales', 'credit notes are Credit Note vouchers');
select is((select count(distinct r ->> 'default_name')::int from public.list_tally_ledgers(current_setting('t.f')::uuid) r where r ->> 'kind' = 'worker'), 2,
  'two workers with one name get different default ledgers');
select ok((select bool_and(r ->> 'default_name' like 'Ramesh%') from public.list_tally_ledgers(current_setting('t.f')::uuid) r where r ->> 'kind' = 'worker'),
  'and both still start with the name');

select * from finish();
rollback;
