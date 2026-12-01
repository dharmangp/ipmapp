-- Site reporting visibility: transport requests and DPRs follow project visibility; notifications are
-- personal; the outbox and report runs are server-only; transport photos in storage.
begin;
select plan(10);

select tests.create_user('adm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('b@g.in');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select public.create_firm('Firm G', null);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se@x.in','se2@x.in']) e;
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in')]);

select tests.clear_authentication();
insert into public.transport_requests (id, firm_id, number, project_id, kind, title, needed_on, requested_by) values
  ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, 1, current_setting('t.p')::uuid, 'machine', 'Mixer',
   current_date, tests.get_user_id('se@x.in'));
insert into public.dprs (firm_id, project_id, date) values (current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_date);
insert into public.notifications (firm_id, user_id, kind, title, dedupe_key) values
  (current_setting('t.f')::uuid, tests.get_user_id('adm@x.in'), 'low_stock', 'Cement low', 'k1'),
  (current_setting('t.f')::uuid, tests.get_user_id('se@x.in'), 'off_site_punch', 'Off-site', 'k2');
insert into public.email_outbox (firm_id, to_email, subject, html) values (current_setting('t.f')::uuid, 'a@x.in', 'S', 'H');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.transport_requests) + (select count(*)::int from public.dprs), 2,
  'site engineer on the project sees the request and the DPR');
select is((select array_agg(title) from public.notifications), array['Off-site'], 'only own notifications');
select ok(public.can_access_project_file(current_setting('t.f') || '/transport/00000000-0000-0000-0000-0000000000a1/a.jpg', 'write'),
  'the raiser can upload a transport photo');

select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select is((select count(*)::int from public.transport_requests) + (select count(*)::int from public.dprs), 0,
  'site engineer not on the project sees nothing');
select ok(not public.can_access_project_file(current_setting('t.f') || '/transport/00000000-0000-0000-0000-0000000000a1/a.jpg', 'read'),
  'and cannot read its photos');

select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select is((select count(*)::int from public.email_outbox) + (select count(*)::int from public.report_runs), 0,
  'the outbox and report runs are server-only, even for an admin');
select is((select count(*)::int from public.notifications), 1, 'admin sees only their own notification');

select tests.authenticate_as(tests.get_user_id('b@g.in'));
select is((select count(*)::int from public.transport_requests) + (select count(*)::int from public.dprs)
        + (select count(*)::int from public.notifications), 0, 'another firm sees nothing');

select tests.clear_authentication();
select ok(exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'notifications'),
  'notifications are published for realtime');
select ok(exists (select 1 from storage.buckets where id = 'reports' and not public), 'private reports bucket exists');

select * from finish();
rollback;
