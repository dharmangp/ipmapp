-- Stage 6 review fixes: the outbox retry cap holds for expired leases; stuck report runs are re-claimed; a creator
-- who lost access fails the run; the agreed transport amount is hidden from people without rate rights; DPR stock
-- writes take the Stage 3 firm lock; service functions stay out of reach of signed-in users.
begin;
select plan(13);

select tests.create_user('adm@x.in');
select tests.create_user('ac@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se@x.in');
select tests.create_user('rider@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'rider@x.in', null, '{rider}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);
select tests.clear_authentication();

-- Outbox: a row whose lease ran out after its fifth attempt is failed, not sent a sixth time.
insert into public.email_outbox (id, firm_id, to_email, subject, html, status, attempts, lease_until) values
  ('00000000-0000-0000-0000-0000000000e1', current_setting('t.f')::uuid, 'a@x.in', 'S', '<p>x</p>', 'sending', 5, now() - interval '1 minute');
select is((select count(*)::int from public.claim_email_batch(10) c where c.id = '00000000-0000-0000-0000-0000000000e1'), 0,
  'an expired lease at 5 attempts is not claimed again');
select is((select status::text from public.email_outbox where id = '00000000-0000-0000-0000-0000000000e1'), 'failed', 'and is marked failed');

-- Report runs: a run left 'claimed' by a crashed function is claimed again after 15 minutes.
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.s', public.upsert_report_schedule(current_setting('t.f')::uuid,
  '{"kind":"payments","frequency":"weekly","recipients":["p@x.in"],"send_hour":7}')::text, true);
select tests.clear_authentication();
select set_config('t.run', (select r ->> 'run_id' from public.claim_due_reports('2026-12-02 08:00+05:30') r), true);
select is((select count(*)::int from public.claim_due_reports('2026-12-02 08:05+05:30')), 0, 'a fresh claim is not taken twice');
update public.report_runs set created_at = now() - interval '1 hour' where id = current_setting('t.run')::uuid;
select is((select (r ->> 'run_id') from public.claim_due_reports('2026-12-02 09:00+05:30') r), current_setting('t.run'),
  'a stuck claimed run is claimed again');
update public.report_runs set status = 'done', created_at = now() - interval '1 hour' where id = current_setting('t.run')::uuid;
select is((select count(*)::int from public.claim_due_reports('2026-12-02 10:00+05:30')), 0, 'a done run is never claimed again');

-- A creator who lost access: the run fails with not_authorized and nothing is returned.
update public.report_runs set period_start = '2000-01-01' where id = current_setting('t.run')::uuid;
update public.firm_memberships set roles = '{site_engineer}'
  where firm_id = current_setting('t.f')::uuid and user_id = tests.get_user_id('ac@x.in');
select is((select count(*)::int from public.claim_due_reports('2026-12-02 11:00+05:30')), 0, 'creator without access: nothing to send');
select is((select status || ' ' || error from public.report_runs where schedule_id = current_setting('t.s')::uuid and period_start <> '2000-01-01'),
  'failed not_authorized', 'and the run is failed with not_authorized');

-- Transport amount: hidden from the site engineer and the rider; shown to purchase.
insert into public.vendors (id, firm_id, name) values ('00000000-0000-0000-0000-0000000000f1', current_setting('t.f')::uuid, 'Steel House');
insert into public.transport_requests (id, firm_id, number, project_id, kind, status, title, needed_on, requested_by, vendor_id, rider_id, amount_paise)
values ('00000000-0000-0000-0000-0000000000d1', current_setting('t.f')::uuid, 1, current_setting('t.p')::uuid, 'machine', 'assigned',
        'Mixer', current_date + 1, tests.get_user_id('se@x.in'), '00000000-0000-0000-0000-0000000000f1', tests.get_user_id('rider@x.in'), 300000);
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select r ->> 'amount_paise' from public.list_transport_requests(current_setting('t.f')::uuid, 'all') r), null,
  'site engineer: no amount in the list');
select throws_ok($$ select amount_paise from public.transport_requests $$, '42501', null, 'site engineer: the column is not readable');
select tests.authenticate_as(tests.get_user_id('rider@x.in'));
select is((select r ->> 'amount_paise' from public.list_transport_requests(current_setting('t.f')::uuid, 'all') r), null,
  'rider: no amount in the list');
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select is((select r ->> 'amount_paise' from public.list_transport_requests(current_setting('t.f')::uuid, 'all') r), '300000',
  'purchase: the amount is shown');
select tests.clear_authentication();

-- DPR stock writes serialise on the firm row, like every Stage 3 stock-reducing write; submit takes the same lock.
select ok(pg_get_functiondef('public.record_material_use(uuid, date, uuid, numeric, text)'::regprocedure) ~* 'from public\.firms[^;]*for update'
      and pg_get_functiondef('public.submit_dpr(uuid, date)'::regprocedure) ~* 'from public\.firms[^;]*for update',
  'material use and DPR submit lock the firm row');

-- Service functions are not executable by signed-in users.
select ok(not has_function_privilege('authenticated', 'public.claim_email_batch(int)', 'execute')
      and not has_function_privilege('authenticated', 'public.mark_email(uuid, public.outbox_status, text, text)', 'execute')
      and not has_function_privilege('authenticated', 'public.claim_due_reports(timestamptz)', 'execute')
      and not has_function_privilege('authenticated', 'public.complete_report_run(uuid, text, text)', 'execute'),
  'service functions are not executable by authenticated');

select * from finish();
rollback;
