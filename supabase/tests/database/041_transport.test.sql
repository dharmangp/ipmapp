-- Transport / machine / tool requests: draft → approval → assign → pickup photo → drop photo; bill link.
begin;
select plan(15);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('pu@x.in');
select tests.create_user('se@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('rider@x.in');
select tests.create_user('ac@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'pu@x.in', null, '{purchase_manager}');
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se@x.in','se2@x.in']) e;
select public.invite_member(current_setting('t.f')::uuid, 'rider@x.in', null, '{rider}');
select public.invite_member(current_setting('t.f')::uuid, 'ac@x.in', null, '{accountant}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se@x.in'), tests.get_user_id('pm@x.in')]);
select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select set_config('t.v', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Steel House"}')::text, true);
select set_config('t.v2', public.upsert_vendor(current_setting('t.f')::uuid, '{"name":"Other Vendor"}')::text, true);
select tests.clear_authentication();
select set_config('t.tomorrow', ((now() at time zone 'Asia/Kolkata')::date + 1)::text, true);
select set_config('t.mat', (select id::text from public.cost_heads where firm_id = current_setting('t.f')::uuid and name = 'Machinery'), true);

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select set_config('t.r', public.create_transport_request(current_setting('t.p')::uuid, jsonb_build_object('kind', 'machine',
  'title', 'Concrete mixer', 'days', 2, 'needed_on', current_setting('t.tomorrow')))::text, true);
select is((select number || ' ' || status from public.transport_requests where id = current_setting('t.r')::uuid), '1 draft', 'TM-0001 drafted');
select throws_ok(format($$ select public.create_transport_request(%L, %L) $$, current_setting('t.p'),
  jsonb_build_object('kind', 'transport', 'title', 'Sand', 'needed_on', (now() at time zone 'Asia/Kolkata')::date - 1)),
  'P0001', 'invalid_dates', 'needed yesterday is refused');
select public.submit_transport_request(current_setting('t.r')::uuid);
select is((select status::text from public.transport_requests where id = current_setting('t.r')::uuid), 'pending_approval', 'submitted');
select throws_ok(format($$ select public.decide_transport_request(%L, true, null) $$, current_setting('t.r')),
  'P0001', 'not_authorized', 'the raiser cannot approve');

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.decide_transport_request(%L, false, '') $$, current_setting('t.r')),
  'P0001', 'invalid_input', 'rejecting needs a reason');
select public.decide_transport_request(current_setting('t.r')::uuid, true, null);
select is((select status::text from public.transport_requests where id = current_setting('t.r')::uuid), 'approved', 'approved');

select tests.authenticate_as(tests.get_user_id('pu@x.in'));
select public.assign_transport(current_setting('t.r')::uuid, current_setting('t.v')::uuid, tests.get_user_id('rider@x.in'), 300000);
select is((select (r ->> 'status') || ' ' || (r ->> 'amount_paise') from public.list_transport_requests(current_setting('t.f')::uuid, 'all') r
           where r ->> 'id' = current_setting('t.r')), 'assigned 300000', 'assigned');

select tests.clear_authentication();
insert into storage.objects (bucket_id, name) values
  ('project-files', current_setting('t.f') || '/transport/' || current_setting('t.r') || '/p.jpg'),
  ('project-files', current_setting('t.f') || '/transport/' || current_setting('t.r') || '/d.jpg');
select tests.authenticate_as(tests.get_user_id('rider@x.in'));
select throws_ok(format($$ select public.start_transport(%L, '{}') $$, current_setting('t.r')),
  'P0001', 'invalid_input', 'pickup needs a photo');
select public.start_transport(current_setting('t.r')::uuid, array[current_setting('t.f') || '/transport/' || current_setting('t.r') || '/p.jpg']);
select is((select status::text from public.transport_requests where id = current_setting('t.r')::uuid), 'in_progress', 'picked up');
select throws_ok(format($$ select public.complete_transport(%L, %L) $$, current_setting('t.r'),
  array[current_setting('t.f') || '/transport/' || current_setting('t.r') || '/missing.jpg']),
  'P0001', 'invalid_input', 'a photo that is not in storage is refused');
select public.complete_transport(current_setting('t.r')::uuid, array[current_setting('t.f') || '/transport/' || current_setting('t.r') || '/d.jpg']);
select is((select status::text from public.transport_requests where id = current_setting('t.r')::uuid), 'completed', 'dropped');

-- The vendor bill links back.
select tests.authenticate_as(tests.get_user_id('ac@x.in'));
select set_config('t.b', public.record_purchase_bill(jsonb_build_object('id', gen_random_uuid(), 'vendor_id', current_setting('t.v'),
  'project_id', current_setting('t.p'), 'cost_head_id', current_setting('t.mat'), 'bill_no', 'SH-9', 'bill_date',
  (now() at time zone 'Asia/Kolkata')::date, 'bill_type', 'non_gst', 'transport_request_id', current_setting('t.r'),
  'lines', '[{"description":"Mixer 2 days","qty":1,"rate_paise":300000}]'::jsonb))::text, true);
select is((select transport_request_id::text from public.purchase_bills where id = current_setting('t.b')::uuid), current_setting('t.r'), 'bill links to TM-0001');
select throws_ok(format($$ select public.record_purchase_bill(%L) $$, jsonb_build_object('id', gen_random_uuid(), 'vendor_id', current_setting('t.v2'),
  'project_id', current_setting('t.p'), 'cost_head_id', current_setting('t.mat'), 'bill_no', 'OV-1', 'bill_date',
  (now() at time zone 'Asia/Kolkata')::date, 'bill_type', 'non_gst', 'transport_request_id', current_setting('t.r'),
  'lines', '[{"description":"x","qty":1,"rate_paise":100}]'::jsonb)), 'P0001', 'invalid_input', 'another vendor cannot bill it');

select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select is((select count(*)::int from public.list_transport_requests(current_setting('t.f')::uuid, 'all')), 0, 'not on the project: nothing listed');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is((select count(*)::int from public.list_transport_requests(current_setting('t.f')::uuid, 'mine')), 1, 'the raiser lists their own');

select * from finish();
rollback;
