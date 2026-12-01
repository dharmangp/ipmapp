-- CRM: leads with a normalised-phone duplicate check, calls and follow-up views, CSV import, conversion into a
-- project that invites the client, and the invitation carrying the client onto that project.
begin;
select plan(19);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('g@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.authenticate_as(tests.get_user_id('g@x.in'));
select set_config('t.g', public.create_firm('Firm G', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id in (current_setting('t.f')::uuid, current_setting('t.g')::uuid);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select set_config('t.tomorrow', ((now() at time zone 'Asia/Kolkata')::date + 1)::text, true);

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select set_config('t.l', public.upsert_lead(current_setting('t.f')::uuid, jsonb_build_object('name', 'Mrs Kapoor', 'phone', '09820012345',
  'email', 'kapoor@x.in', 'project_type', 'residential', 'area_sqft', 1450, 'location', 'Juhu', 'tags', '["3BHK"]'::jsonb))::text, true);
select is((select phone from public.leads where id = current_setting('t.l')::uuid), '+919820012345', 'phone stored normalised');
select throws_ok(format($$ select public.upsert_lead(%L, '{"name":"Dup","phone":"+91 98200 12345"}') $$, current_setting('t.f')),
  'P0001', 'duplicate_lead', 'the same number written differently is a duplicate');
select throws_ok(format($$ select public.upsert_lead(%L, '{"name":"Bad","phone":"12345"}') $$, current_setting('t.f')),
  'P0001', 'invalid_phone', 'an invalid phone is refused');
select lives_ok(format($$ select public.upsert_lead(%L, jsonb_build_object('id', %L, 'name', 'Mrs Kapoor', 'phone', '9820012345', 'location', 'Juhu West')) $$,
  current_setting('t.f'), current_setting('t.l')), 'editing a lead keeps its own phone');

select public.log_lead_call(current_setting('t.l')::uuid, 'connected', 'Wants 3BHK', current_setting('t.tomorrow')::date);
select is((select stage::text from public.leads where id = current_setting('t.l')::uuid), 'contacted', 'a call moves new to contacted');
select is((select count(*)::int from public.list_leads(current_setting('t.f')::uuid, 'tomorrow', null)), 1, 'tomorrow view');
select is((select count(*)::int from public.list_leads(current_setting('t.f')::uuid, 'today', null)), 0, 'today view');
select is((select (r -> 'last_call' ->> 'outcome') from public.list_leads(current_setting('t.f')::uuid, 'all', null) r), 'connected', 'last call shown');
select throws_ok(format($$ select public.set_lead_stage(%L, 'lost', null) $$, current_setting('t.l')), 'P0001', 'invalid_input', 'lost needs a reason');

select is(public.import_leads(current_setting('t.f')::uuid, '[{"name":"Mr Shah","phone":"9876543210"},{"name":"Again","phone":"+919820012345"},{"name":"No phone"}]'::jsonb),
  '{"inserted": 1, "duplicates": [{"row": 1, "phone": "+919820012345"}], "invalid": [2]}'::jsonb, 'import: 1 added, 1 duplicate, 1 invalid');
select is(public.import_leads(current_setting('t.f')::uuid, '[{"name":"A","phone":"9811111111"},{"name":"B","phone":"09811111111"}]'::jsonb) -> 'duplicates',
  '[{"row": 1, "phone": "+919811111111"}]'::jsonb, 'a repeat within the file is a duplicate');

-- Conversion
select set_config('t.p', public.convert_lead(current_setting('t.l')::uuid, jsonb_build_object('start_date', '2026-12-10', 'site_address', 'Juhu, Mumbai'))::text, true);
select is((select client_name || ' ' || client_phone || ' ' || type from public.projects where id = current_setting('t.p')::uuid),
  'Mrs Kapoor +919820012345 residential', 'project carries the client details');
select is((select stage || ' ' || (project_id = current_setting('t.p')::uuid) from public.leads where id = current_setting('t.l')::uuid), 'won true', 'lead won and linked');
select tests.clear_authentication();
select is((select roles::text || ' ' || (project_ids = array[current_setting('t.p')::uuid]) from public.invitations
           where firm_id = current_setting('t.f')::uuid and phone = '+919820012345'), '{client} true', 'client invitation carries the project');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.convert_lead(%L, '{"start_date":"2026-12-10"}') $$, current_setting('t.l')),
  'P0001', 'invalid_state', 'converting twice is refused');

select tests.clear_authentication();
select tests.create_user('kapoor@other.in', '+919820012345');
select tests.authenticate_as(tests.get_user_id('kapoor@other.in'));
select public.accept_pending_invitations();
select is(public.is_portal_client(current_setting('t.p')::uuid), true, 'the client joins the converted project as a portal client');

-- Another firm may hold the same number; a site engineer may not manage leads.
select tests.authenticate_as(tests.get_user_id('g@x.in'));
select lives_ok(format($$ select public.upsert_lead(%L, '{"name":"Kapoor at G","phone":"9820012345"}') $$, current_setting('t.g')),
  'another firm can hold the same number');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.upsert_lead(%L, '{"name":"X","phone":"9822222222"}') $$, current_setting('t.f')),
  'P0001', 'not_authorized', 'site engineer cannot manage leads');

select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.upsert_message_template(current_setting('t.f')::uuid, '{"name":"Intro","body":"Hi {name}, {firm} here"}');
select is((select count(*)::int from public.message_templates), 1, 'template saved');

select * from finish();
rollback;
