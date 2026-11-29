-- Project files in Storage (private bucket, path-based policies), file records, comments.
begin;
select plan(11);

select tests.create_user('adm@x.in');
select tests.create_user('se1@x.in');
select tests.create_user('se2@x.in');
select tests.create_user('se3@x.in');
select tests.create_user('b@g.in');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select public.create_firm('Firm G', null);
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select set_config('t.f', public.create_firm('Firm F', null)::text, true);
select tests.clear_authentication();
update public.firms set status = 'free_forever' where id = current_setting('t.f')::uuid; -- enough seats
select tests.authenticate_as(tests.get_user_id('adm@x.in'));
select public.invite_member(current_setting('t.f')::uuid, e, null, '{site_engineer}') from unnest(array['se1@x.in','se2@x.in','se3@x.in']) e;
select set_config('t.p', public.create_project(current_setting('t.f')::uuid, 'Proj P', '{"start_date":"2026-12-01"}')::text, true);
select public.set_project_members(current_setting('t.p')::uuid, array[tests.get_user_id('se1@x.in'), tests.get_user_id('se3@x.in')]);
select set_config('t.path', current_setting('t.f') || '/projects/' || current_setting('t.p') || '/', true);

-- Storage policies
select tests.authenticate_as(tests.get_user_id('se1@x.in'));
select lives_ok(format($$ insert into storage.objects (bucket_id, name, owner_id) values ('project-files', %L, %L) $$,
  current_setting('t.path') || 'a.jpg', tests.get_user_id('se1@x.in')), 'project member uploads');
select tests.authenticate_as(tests.get_user_id('se2@x.in'));
select throws_ok(format($$ insert into storage.objects (bucket_id, name) values ('project-files', %L) $$, current_setting('t.path') || 'b.jpg'),
  '42501', null, 'Review Focus #1: non-member cannot upload');
select is((select count(*)::int from storage.objects where name like current_setting('t.path') || '%'), 0,
  'Review Focus #1: non-member cannot read the project''s files');
select tests.authenticate_as(tests.get_user_id('b@g.in'));
select is((select count(*)::int from storage.objects where name like current_setting('t.path') || '%'), 0, 'other firm reads nothing');
select tests.authenticate_as(tests.get_user_id('se1@x.in'));
select throws_ok(format($$ insert into storage.objects (bucket_id, name) values ('project-files', %L) $$,
  current_setting('t.f') || '/projects/not-a-uuid/x.jpg'), '42501', null, 'garbage path is denied, not an error');

-- File records
select throws_ok(format($$ select public.register_project_file(%L, %L, 'x.jpg', 'image/jpeg', 10, 'photo') $$,
  current_setting('t.p'), 'someone/projects/else/x.jpg'), 'P0001', 'invalid_input', 'path must be under this project');
select set_config('t.file', public.register_project_file(current_setting('t.p')::uuid, current_setting('t.path') || 'a.jpg',
  'a.jpg', 'image/jpeg', 10, 'photo', jsonb_build_object('caption', 'Kitchen wall'))::text, true);
select isnt(nullif(current_setting('t.file'), ''), null, 'file registered');
select tests.authenticate_as(tests.get_user_id('se3@x.in'));
select throws_ok(format($$ select public.delete_project_file(%L) $$, current_setting('t.file')),
  'P0001', 'not_authorized', 'another member who is not a manager cannot delete');
select tests.authenticate_as(tests.get_user_id('se1@x.in'));
select is(public.delete_project_file(current_setting('t.file')::uuid), current_setting('t.path') || 'a.jpg', 'uploader deletes; path returned');

-- Comments
select throws_ok(format($$ select public.add_comment(%L, '   ') $$, current_setting('t.p')), 'P0001', 'invalid_input', 'empty comment refused');
select lives_ok(format($$ select public.add_comment(%L, 'Tiles arrive Monday') $$, current_setting('t.p')), 'comment added');

select * from finish();
rollback;
