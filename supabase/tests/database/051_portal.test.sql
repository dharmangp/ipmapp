-- Client portal: what a portal client sees (own projects only, portal-safe content), variation decisions,
-- snag-list and handover sign-offs, the handover gate, and client actions during the read-only grace.
begin;
select plan(20);

select tests.create_user('adm@x.in');
select tests.create_user('pm@x.in');
select tests.create_user('dev@x.in');
select tests.create_user('cleo@x.in');
select tests.create_user('gadm@x.in');
select tests.create_user('gina@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.authenticate_as(tests.get_user_id('gadm@x.in'));
select set_config('t.g', public.create_firm('Firm G', null)::text, true);
select public.invite_member(current_setting('t.g')::uuid, 'gina@x.in', null, '{client}');
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id in (current_setting('t.f')::uuid, current_setting('t.g')::uuid);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'pm@x.in', null, '{project_manager}');
select public.invite_member(current_setting('t.f')::uuid, 'dev@x.in', null, '{designer}');
select public.invite_member(current_setting('t.f')::uuid, 'cleo@x.in', null, '{client}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select set_config('t.q', public.create_project(current_setting('t.f')::uuid, 'Bose Villa', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('pm@x.in'), tests.get_user_id('dev@x.in'), tests.get_user_id('cleo@x.in')]);
select tests.clear_authentication();

-- Content: a plain photo and an issue photo; a shared and an unshared DPR; an issued invoice; variations; a snag;
-- a draft and a pending approval item.
insert into public.issues (id, firm_id, project_id, title) values ('00000000-0000-0000-0000-0000000000a1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Leak');
insert into public.project_files (firm_id, project_id, kind, path, name, size_bytes) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'photo', current_setting('t.f') || '/projects/' || current_setting('t.p') || '/plain.jpg', 'plain.jpg', 10);
insert into public.project_files (firm_id, project_id, kind, path, name, size_bytes, issue_id) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'photo', current_setting('t.f') || '/projects/' || current_setting('t.p') || '/issue.jpg', 'issue.jpg', 10,
   '00000000-0000-0000-0000-0000000000a1');
insert into public.dprs (id, firm_id, project_id, date, status, shared_with_client, snapshot) values
  ('00000000-0000-0000-0000-0000000000d1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_date - 2, 'submitted', true, '{}'),
  ('00000000-0000-0000-0000-0000000000d2', current_setting('t.f')::uuid, current_setting('t.p')::uuid, current_date - 1, 'submitted', false, '{}');
insert into public.sales_invoices (id, firm_id, kind, status, project_id, number, fy, issue_date, client_name, place_of_supply, total_paise) values
  ('00000000-0000-0000-0000-0000000000e1', current_setting('t.f')::uuid, 'tax_invoice', 'issued', current_setting('t.p')::uuid, 'INV/2026-27/0001',
   '2026-27', current_date, 'Mr Sharma', '27', 11800000);
insert into public.variations (id, firm_id, project_id, title, amount_paise) values
  ('00000000-0000-0000-0000-0000000000b1', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Extra shelf', 500000),
  ('00000000-0000-0000-0000-0000000000b2', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Pelmet', 200000);
insert into public.snags (id, firm_id, project_id, activity_id, title) values
  ('00000000-0000-0000-0000-0000000000c1', current_setting('t.f')::uuid, current_setting('t.p')::uuid,
   (select id from public.activities where project_id = current_setting('t.p')::uuid and kind = 'snag_walkthrough'), 'Door scratch');
insert into public.approval_items (firm_id, project_id, title, category, status) values
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Draft tile', 'tile', 'draft'),
  (current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Laminate', 'laminate', 'pending');

-- What Cleo sees
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select is((select string_agg(r ->> 'name', ',') from public.portal_projects() r), 'Sharma Residence', 'only her project');
select throws_ok(format($$ select public.portal_project(%L) $$, current_setting('t.q')), 'P0001', 'not_authorized', 'not another project');
select set_config('t.pp', public.portal_project(current_setting('t.p')::uuid)::text, true);
select is((select string_agg(e ->> 'path', ',') from jsonb_array_elements(current_setting('t.pp')::jsonb -> 'photos') e),
  current_setting('t.f') || '/projects/' || current_setting('t.p') || '/plain.jpg', 'photos exclude issue photos');
select is((select string_agg(e ->> 'id', ',') from jsonb_array_elements(current_setting('t.pp')::jsonb -> 'reports') e),
  '00000000-0000-0000-0000-0000000000d1', 'reports are the shared DPRs only');
select is((current_setting('t.pp')::jsonb -> 'money' ->> 'balance_due_paise')::bigint, 11800000::bigint, 'balance due');
select is((select string_agg(e ->> 'title', ',') from jsonb_array_elements(current_setting('t.pp')::jsonb -> 'approvals') e), 'Laminate',
  'approvals exclude drafts');
select ok(jsonb_array_length(current_setting('t.pp')::jsonb -> 'phases') = 5 and jsonb_array_length(current_setting('t.pp')::jsonb -> 'upcoming') = 5,
  'phases and upcoming activities');
select throws_ok($$ select public.portal_dpr('00000000-0000-0000-0000-0000000000d2') $$, 'P0001', 'not_authorized', 'an unshared DPR is not readable');
select tests.authenticate_as(tests.get_user_id('gina@x.in'));
select is((select count(*)::int from public.portal_projects()), 0, 'another firm''s client sees nothing');
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select lives_ok(format($$ select public.portal_project(%L) $$, current_setting('t.p')), 'the firm can preview the portal');

-- Decisions
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select throws_ok($$ select public.client_decide_variation('00000000-0000-0000-0000-0000000000b1', false, null) $$, 'P0001', 'invalid_input',
  'rejecting needs a reason');
select public.client_decide_variation('00000000-0000-0000-0000-0000000000b1', true, null);
select tests.authenticate_as(tests.get_user_id('pm@x.in'));
select public.set_variation_status('00000000-0000-0000-0000-0000000000b2', 'rejected');
select tests.clear_authentication();
select is((select string_agg(status || ':' || decided_via, ',' order by title) from public.variations where project_id = current_setting('t.p')::uuid),
  'approved:client,rejected:firm', 'who decided is recorded');

-- Sign-offs and the handover gate
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select lives_ok(format($$ select public.client_signoff(%L, 'snag_list', true, null) $$, current_setting('t.p')), 'snag list signed off');
select throws_ok(format($$ select public.client_signoff(%L, 'handover', true, null) $$, current_setting('t.p')), 'P0001', 'open_snags',
  'handover refused with an open snag');
select tests.clear_authentication();
update public.snags set status = 'closed' where id = '00000000-0000-0000-0000-0000000000c1';
select throws_ok(format($$ update public.activities set status = 'done' where project_id = %L and kind = 'handover' $$, current_setting('t.p')),
  'P0001', 'signoff_pending', 'handover activity waits for the client''s sign-off');
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select public.client_signoff(current_setting('t.p')::uuid, 'handover', true, 'All good');
select tests.clear_authentication();
update public.activities set status = 'done' where project_id = current_setting('t.p')::uuid and kind = 'handover';
select is((select status::text from public.activities where project_id = current_setting('t.p')::uuid and kind = 'handover'), 'done',
  'handover done after sign-off');

-- Read-only grace: clients keep commenting and deciding; designers can't send.
update public.firms set status = 'trial', trial_ends_at = now() - interval '1 day' where id = current_setting('t.f')::uuid;
insert into public.approval_options (firm_id, item_id, revision, label)
select current_setting('t.f')::uuid, id, 1, 'A' from public.approval_items where title = 'Draft tile';
insert into public.variations (id, firm_id, project_id, title, amount_paise) values
  ('00000000-0000-0000-0000-0000000000b3', current_setting('t.f')::uuid, current_setting('t.p')::uuid, 'Mirror', 300000);
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select lives_ok(format($$ select public.add_comment(%L, 'Looks great') $$, current_setting('t.p')), 'client comments in grace');
select lives_ok($$ select public.client_decide_variation('00000000-0000-0000-0000-0000000000b3', true, null) $$, 'client decides in grace');
select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select throws_ok(format($$ select public.send_approval(%L) $$, (select id from public.approval_items where title = 'Draft tile')),
  'P0001', 'firm_read_only', 'designer cannot send in grace');
select tests.clear_authentication();
update public.firms set trial_ends_at = now() - interval '40 days' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select throws_ok(format($$ select public.add_comment(%L, 'Hello?') $$, current_setting('t.p')), 'P0001', 'firm_read_only', 'after the grace, read only');

select * from finish();
rollback;
