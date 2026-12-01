-- Reports: report_table shapes and permissions; schedule periods (IST, Monday weeks, months); claiming due runs
-- once; completing a run queues emails; the outbox claim/lease/retry cycle; service-only functions.
begin;
select plan(14);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('se@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select tests.clear_authentication();
insert into public.vendors (id, firm_id, name) values ('00000000-0000-0000-0000-0000000000f1', current_setting('t.f')::uuid, 'Shree Traders');
insert into public.payments (firm_id, party, vendor_id, kind, status, amount_paise, paid_on, mode, reference) values
  (current_setting('t.f')::uuid, 'vendor', '00000000-0000-0000-0000-0000000000f1', 'vendor_bill', 'confirmed', 1000000, '2026-11-25', 'upi', 'UTR1');

select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select ok(exists (select 1 from jsonb_array_elements(public.report_table(current_setting('t.f')::uuid, 'payments', null, '2026-11-01', '2026-11-30') -> 'rows') r
                  where r::text like '%Shree Traders%' and r::text like '%₹10,000%'), 'payments report lists the vendor payment');
select is(public.report_table(current_setting('t.f')::uuid, 'payments', null, '2026-11-01', '2026-11-30') -> 'totals' ->> 0, 'Total',
  'with a totals row');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.report_table(%L, 'payments', null, '2026-11-01', '2026-11-30') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'site engineer cannot read payments');

select tests.clear_authentication();
select is((select period_start || ' ' || period_end from public.report_period('daily', '2026-12-02 06:00+05:30')), '2026-12-01 2026-12-01', 'daily: yesterday');
select is((select period_start || ' ' || period_end from public.report_period('weekly', '2026-12-02 06:00+05:30')), '2026-11-23 2026-11-29', 'weekly: last Monday–Sunday');
select is((select period_start || ' ' || period_end from public.report_period('monthly', '2026-12-02 06:00+05:30')), '2026-11-01 2026-11-30', 'monthly: last month');

-- Review Focus 3
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.s', public.upsert_report_schedule(current_setting('t.f')::uuid,
  '{"kind":"payments","frequency":"weekly","recipients":["Partner@x.in","client@x.in"],"send_hour":7}')::text, true);
select throws_ok(format($$ select public.upsert_report_schedule(%L, '{"kind":"dpr","frequency":"daily","recipients":["a@x.in"]}') $$,
  current_setting('t.f')), 'P0001', 'invalid_input', 'a DPR schedule needs a project');
select throws_ok(format($$ select public.upsert_report_schedule(%L, '{"kind":"payments","frequency":"weekly","recipients":["x@"]}') $$,
  current_setting('t.f')), 'P0001', 'invalid_input', 'a bad email is refused');
select tests.clear_authentication();
select is((select count(*)::int from public.claim_due_reports('2026-12-02 06:00+05:30')), 0, 'before the send hour: nothing due');
select set_config('t.run', (select r ->> 'run_id' from public.claim_due_reports('2026-12-02 08:00+05:30') r), true);
select is((select count(*)::int from public.claim_due_reports('2026-12-02 09:00+05:30')), 0, 'claimed once per period');

select public.complete_report_run(current_setting('t.run')::uuid, current_setting('t.f') || '/run.pdf', null);
select is((select count(*)::int from public.email_outbox where attachment_path is not null and to_email in ('partner@x.in', 'client@x.in')), 2,
  'one email per recipient, with the PDF');

-- Review Focus 4
select is((select count(*)::int from public.claim_email_batch(10) e where e.firm_id = current_setting('t.f')::uuid), 2, 'claim both');
select is((select count(*)::int from public.claim_email_batch(10) e where e.firm_id = current_setting('t.f')::uuid), 0, 'leased rows are not claimed twice');
select public.mark_email(id, 'failed', null, 'boom') from public.email_outbox where firm_id = current_setting('t.f')::uuid;
do $$ begin
  for i in 1..4 loop
    perform public.mark_email(e.id, 'failed', null, 'boom') from public.claim_email_batch(10) e;
  end loop;
end $$;
select is((select count(*)::int from public.email_outbox where firm_id = current_setting('t.f')::uuid and status = 'failed' and attempts = 5), 2, 'gives up after 5 tries');

select * from finish();
rollback;
