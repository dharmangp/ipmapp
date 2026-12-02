-- Stage 7B visibility: BOQ lines and MB entries follow project visibility (clients excluded); contract rates are not
-- selectable by users; Tally tables need accounts.manage.
begin;
select plan(9);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('se@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('cleo@x.in');
select tests.create_user('g@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.authenticate_as(tests.get_user_id('g@x.in'));
select public.create_firm('Firm G', null);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se@x.in', 'se2@x.in']) e;
select public.invite_member(current_setting('t.f')::uuid, 'cleo@x.in', null, '{client}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in'), tests.get_user_id('cleo@x.in')]);
select tests.clear_authentication();

insert into public.boq_lines (id, firm_id, project_id, position, item, unit, qty, rate_paise, amount_paise) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 1, 'Kitchen shutters', 'sqm', 12, 420000, 5040000);
insert into public.mb_entries (firm_id, boq_line_id, measured_on, qty) values
  (current_setting('t.f')::uuid, '00000000-0000-0000-0000-0000000000b1', current_date, 6);
insert into public.tally_ledger_map (firm_id, kind, ledger_name) values (current_setting('t.f')::uuid, 'bank', 'HDFC Bank');
insert into public.tally_exports (firm_id, voucher_type, from_date, to_date, item_count) values
  (current_setting('t.f')::uuid, 'purchase', '2026-11-01', '2026-11-30', 0);

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.boq_lines) + (select count(*)::int from public.mb_entries), 2, 'site engineer on the project reads lines and entries');
select throws_ok($$ select rate_paise from public.boq_lines $$, '42501', null, 'contract rates are not selectable');
select throws_ok($$ select amount_paise from public.boq_lines $$, '42501', null, 'nor amounts');
select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select is((select count(*)::int from public.boq_lines), 0, 'not on the project: nothing');
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select is((select count(*)::int from public.boq_lines) + (select count(*)::int from public.mb_entries), 0, 'portal client: nothing');
select tests.authenticate_as(tests.get_user_id('g@x.in'));
select is((select count(*)::int from public.boq_lines) + (select count(*)::int from public.tally_ledger_map), 0, 'another firm: nothing');
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select is((select count(*)::int from public.tally_ledger_map) + (select count(*)::int from public.tally_exports), 2, 'the accountant reads Tally tables');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select is((select count(*)::int from public.tally_ledger_map) + (select count(*)::int from public.tally_exports), 0, 'the PM does not');
select is((select count(*)::int from public.permission_catalog where key in ('boq.manage', 'boq.measure')), 2, 'BOQ permissions exist');

select * from finish();
rollback;
