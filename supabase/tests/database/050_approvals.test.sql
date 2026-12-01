-- Design approvals: options per revision, send → respond (changes → next revision), approve locks the item,
-- a change after approval becomes a variation, and pending approvals block their linked activities.
begin;
select plan(18);

select tests.create_user('adm@x.in');
select tests.create_user('dev@x.in');
select tests.create_user('se@x.in');
select tests.create_user('cleo@x.in');
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid;
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, 'dev@x.in', null, '{designer}');
select public.invite_member(current_setting('t.f')::uuid, 'se@x.in', null, '{site_engineer}');
select public.invite_member(current_setting('t.f')::uuid, 'cleo@x.in', null, '{client}');
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Sharma Residence', '{"start_date":"2026-11-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid,
  array[tests.get_user_id('dev@x.in'), tests.get_user_id('se@x.in'), tests.get_user_id('cleo@x.in')]);
select tests.clear_authentication();
select set_config('t.a16', (select id::text from public.activities where project_id = current_setting('t.p')::uuid and code = '16'), true);
select set_config('t.dir', current_setting('t.f') || '/projects/' || current_setting('t.p') || '/approvals/', true);

select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select set_config('t.i', public.upsert_approval_item(current_setting('t.p')::uuid, jsonb_build_object('title', 'Kitchen laminate',
  'room', 'Kitchen', 'category', 'laminate', 'due_date', '2026-12-20', 'blocks_activities', true,
  'activity_ids', jsonb_build_array(current_setting('t.a16'))))::text, true);
select throws_ok(format($$ select public.send_approval(%L) $$, current_setting('t.i')), 'P0001', 'invalid_input', 'no options yet');
select throws_ok(format($$ select public.add_approval_option(%L, jsonb_build_object('label', 'Oak', 'files',
  jsonb_build_array(jsonb_build_object('path', %L, 'name', 'x.jpg')))) $$, current_setting('t.i'), current_setting('t.dir') || current_setting('t.i') || '/missing.jpg'),
  'P0001', 'invalid_input', 'a file must exist in storage');
select tests.clear_authentication();
insert into storage.objects (bucket_id, name) values
  ('project-files', current_setting('t.dir') || current_setting('t.i') || '/oak.jpg'),
  ('project-files', current_setting('t.dir') || current_setting('t.i') || '/walnut.pdf');
select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select set_config('t.o1', public.add_approval_option(current_setting('t.i')::uuid, jsonb_build_object('label', 'Oak', 'code', 'MR-101',
  'brand', 'Merino', 'files', jsonb_build_array(jsonb_build_object('path', current_setting('t.dir') || current_setting('t.i') || '/oak.jpg',
  'name', 'oak.jpg', 'mime', 'image/jpeg'))))::text, true);
select set_config('t.o2', public.add_approval_option(current_setting('t.i')::uuid, jsonb_build_object('label', 'Walnut', 'price_diff_paise', 450000,
  'files', jsonb_build_array(jsonb_build_object('path', current_setting('t.dir') || current_setting('t.i') || '/walnut.pdf', 'name', 'walnut.pdf'))))::text, true);
select public.send_approval(current_setting('t.i')::uuid);
select is((select status::text from public.approval_items where id = current_setting('t.i')::uuid), 'pending', 'sent');
select tests.clear_authentication();
select is((select count(*)::int from public.notifications where kind = 'approval_pending' and user_id = tests.get_user_id('cleo@x.in')), 1,
  'the client is notified');
select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select tests.clear_authentication();
select throws_ok(format($$ update public.activities set status = 'in_progress' where id = %L $$, current_setting('t.a16')),
  'P0001', 'approvals_pending', 'the linked activity cannot start');
select tests.authenticate_as(tests.get_user_id('dev@x.in'));

select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select throws_ok(format($$ select public.respond_approval(%L, null, 'changes', null) $$, current_setting('t.i')), 'P0001', 'invalid_input',
  'changes need a comment');
select public.respond_approval(current_setting('t.i')::uuid, null, 'changes', 'Darker please');
select tests.clear_authentication();
select is((select status || ' ' || revision from public.approval_items where id = current_setting('t.i')::uuid), 'changes_requested 2', 'R2 drafting');
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));

select tests.clear_authentication();
insert into storage.objects (bucket_id, name) values ('project-files', current_setting('t.dir') || current_setting('t.i') || '/wenge.jpg');
select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select set_config('t.o3', public.add_approval_option(current_setting('t.i')::uuid, jsonb_build_object('label', 'Wenge',
  'files', jsonb_build_array(jsonb_build_object('path', current_setting('t.dir') || current_setting('t.i') || '/wenge.jpg', 'name', 'wenge.jpg'))))::text, true);
select public.send_approval(current_setting('t.i')::uuid);

select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select throws_ok(format($$ select public.respond_approval(%L, %L, 'approved', null) $$, current_setting('t.i'), current_setting('t.o1')),
  'P0001', 'invalid_input', 'an option from an older revision cannot be approved');
select public.respond_approval(current_setting('t.i')::uuid, current_setting('t.o3')::uuid, 'approved', null);
select tests.clear_authentication();
select is((select status || ' ' || (approved_option_id = current_setting('t.o3')::uuid) || ' ' || (locked_at is not null)
           from public.approval_items where id = current_setting('t.i')::uuid), 'approved true true', 'approved and locked');
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select is((select jsonb_array_length(r -> 'options') || ' ' || jsonb_array_length(r -> 'responses')
           from public.get_approval_item(current_setting('t.i')::uuid) r), '3 2', 'both revisions and both responses are kept');
select throws_ok(format($$ select public.respond_approval(%L, %L, 'approved', null) $$, current_setting('t.i'), current_setting('t.o3')),
  'P0001', 'approval_locked', 'an approved item takes no more responses');

select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select throws_ok(format($$ select public.upsert_approval_item(%L, jsonb_build_object('id', %L, 'title', 'New', 'category', 'laminate')) $$,
  current_setting('t.p'), current_setting('t.i')), 'P0001', 'approval_locked', 'an approved item cannot be edited');
select tests.clear_authentication();
update public.activities set status = 'in_progress' where id = current_setting('t.a16')::uuid;
select is((select status::text from public.activities where id = current_setting('t.a16')::uuid), 'in_progress', 'the activity starts once approved');

select tests.authenticate_as(tests.get_user_id('dev@x.in'));
select set_config('t.v', public.change_approved_item(current_setting('t.i')::uuid, 'Client wants matt', 250000)::text, true);
select is((select status || ' ' || amount_paise || ' ' || (approval_item_id = current_setting('t.i')::uuid) from public.variations
           where id = current_setting('t.v')::uuid), 'draft 250000 true', 'a change after approval is a draft variation');
select is((select status || ' ' || revision || ' ' || (locked_at is null) from public.approval_items where id = current_setting('t.i')::uuid),
  'changes_requested 3 true', 'and reopens the item at the next revision');
select is((select (r ->> 'overdue')::boolean from public.list_approval_items(current_setting('t.p')::uuid) r), false, 'listed, not overdue');

select tests.authenticate_as(tests.get_user_id('se@x.in'));
select throws_ok(format($$ select public.upsert_approval_item(%L, '{"title":"X","category":"tile"}') $$, current_setting('t.p')),
  'P0001', 'not_authorized', 'site engineer cannot create approval items');
select tests.authenticate_as(tests.get_user_id('cleo@x.in'));
select is((select count(*)::int from public.approval_items), 0, 'the client reads no approval rows directly');

select * from finish();
rollback;
