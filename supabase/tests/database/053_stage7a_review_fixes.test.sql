-- Stage 7A review fixes: clients don't see the firm's people; the portal preview hides money from staff without money
-- rights; clients can't write firm data through Stage 2 member paths; only client-visible comments reach the portal;
-- converting a lead never edits someone else's invitation.
begin;
select plan(15);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('se@x.in');
select tests.create_user('cleo@x.in');
select tests.create_user('cleo2@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, e, null, '{client}') from unnest(array['cleo@x.in', 'cleo2@x.in']) e;
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('pm@x.in'), tests.get_user_id('se@x.in'), tests.get_user_id('cleo@x.in')]);
select tests.clear_authentication();
select set_config('t.a', (select id::text from public.activities where project_id = current_setting('t.p')::uuid order by position limit 1), true);

-- 1. People: a client sees only themselves.
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select throws_ok(format($$ select * from public.list_firm_members(%L) $$, current_setting('t.f')), 'P0001', 'not_authorized',
  'a client cannot list the firm''s members');
select is((select count(*)::int from public.firm_memberships), 1, 'a client reads only their own membership');
select is((select count(*)::int from public.profiles), 1, 'a client reads only their own profile');
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select ok((select count(*) from public.profiles) >= 5, 'staff still read the firm''s profiles, clients included');

-- 2. Portal preview: money only with money rights.
select tests.authenticate_as(tests.get_user_id('se@x.in'));
select is(public.portal_project(current_setting('t.p')::uuid) -> 'money', 'null'::jsonb, 'site engineer preview has no money');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select isnt(public.portal_project(current_setting('t.p')::uuid) -> 'money', 'null'::jsonb, 'admin preview has money');
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select isnt(public.portal_project(current_setting('t.p')::uuid) -> 'money', 'null'::jsonb, 'the client has money');

-- 3. Stage 2 member paths refuse client-only members.
select is(public.can_upload_to_project(current_setting('t.p')::uuid), false, 'a client cannot upload project files');
select throws_ok(format($$ select public.create_issue(%L, 'Hmm', null) $$, current_setting('t.p')), 'P0001', 'not_authorized',
  'a client cannot raise firm issues');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select throws_ok(format($$ select public.create_issue(%L, 'Wall crack', null, null, %L) $$, current_setting('t.p'), tests.get_user_id('cleo@x.in')),
  'P0001', 'invalid_input', 'a client cannot own an issue');
select lives_ok(format($$ select public.create_issue(%L, 'Wall crack', null, null, %L) $$, current_setting('t.p'), tests.get_user_id('se@x.in')),
  'staff can still own issues');

-- 4. Comments: internal by default; the client's own and shared ones reach the portal.
select public.add_comment(current_setting('t.p')::uuid, 'Client pays late, chase the 2nd bill');
select public.add_comment(current_setting('t.p')::uuid, 'Painter comes on Monday', true);
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select public.add_comment(current_setting('t.p')::uuid, 'Thanks!');
select is((select string_agg(e ->> 'body', ' | ' order by e ->> 'created_at') from jsonb_array_elements(public.portal_project(current_setting('t.p')::uuid) -> 'comments') e),
  'Painter comes on Monday | Thanks!', 'the portal shows only client-visible comments');
select tests.clear_authentication();
select is((select count(*)::int from public.project_comments where project_id = current_setting('t.p')::uuid and not client_visible), 1,
  'the internal note stays internal');

-- 5. Conversion never edits another invitation.
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, null, '+919811111111', '{designer}');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select set_config('t.l', public.upsert_lead(current_setting('t.f')::uuid, '{"name":"Mr Iyer","phone":"9811111111"}')::text, true);
select set_config('t.q', public.convert_lead(current_setting('t.l')::uuid, '{"start_date":"2026-12-10"}')::text, true);
select tests.clear_authentication();
select is((select roles::text || ' ' || cardinality(project_ids) from public.invitations where phone = '+919811111111' and roles = '{designer}'),
  '{designer} 0', 'the admin''s designer invitation is untouched');
select is((select count(*)::int from public.invitations where phone = '+919811111111' and roles = '{client}' and project_ids = array[current_setting('t.q')::uuid]),
  1, 'a separate client invitation carries the project');

select * from finish();
rollback;
